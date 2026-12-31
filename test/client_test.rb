# frozen_string_literal: true

require 'minitest/autorun'
require 'openssl'
require 'json'
require_relative '../lib/hadirchat'

class FakeTransport
  attr_reader :calls

  def initialize(responses)
    @responses = responses
    @calls = []
  end

  def call(method, url, headers, body)
    @calls << [method, url, headers, body]
    nxt = @responses.shift
    raise nxt if nxt.is_a?(Exception)

    nxt
  end
end

class ClientTest < Minitest::Test
  def hm(secret, msg) = "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', secret, msg)}"

  def test_signs_the_exact_bytes_it_sends
    t = FakeTransport.new([[201, {}, '{"order":{"id":"A-1001","status":"confirmed"}}']])
    answer = Hadirchat::Client.new('hdr_test_key', 'test-secret', transport: t).commerce.put_order('A-1001', { status: 'confirmed', customer: { name: 'سارة', phone: '+966555000111' } })
    _, url, headers, body = t.calls[0]
    ts = headers['X-Hadir-Timestamp']
    assert_equal 'https://app.hadir.chat/api/v1/hadir/commerce/orders/A-1001', url
    assert_equal hm('test-secret', "#{ts}.PUT./api/v1/hadir/commerce/orders/A-1001.#{body}"), headers['X-Hadir-Signature']
    assert_includes body, 'سارة'
    assert headers['Idempotency-Key'].start_with?('sdk-ruby-')
    assert_equal 'confirmed', Hadirchat::Models::Order.from_h(answer['order']).status
  end

  def test_accounting_payment_signed_under_accounting_with_callers_key
    t = FakeTransport.new([[201, {}, '{"payment":{"id":"PBNK1/2026/00004","duplicate":false}}']])
    answer = Hadirchat::Client.new('hdr_test_key', 'test-secret', transport: t).accounting.record_accounting_payment(
      7, 'INV/2026/00013', { amount_minor: 35000, currency: 'SAR', reference: 'FT1' }, idempotency_key: 'bank-FT1'
    )
    _, url, headers, body = t.calls[0]
    path = '/api/v1/hadir/accounting/connections/7/invoices/INV%2F2026%2F00013/payments'
    assert url.end_with?(path)
    assert_equal 'bank-FT1', headers['Idempotency-Key']
    assert_equal hm('test-secret', "#{headers['X-Hadir-Timestamp']}.POST.#{path}.#{body}"), headers['X-Hadir-Signature']
    assert_equal false, answer['payment']['duplicate']
  end

  def test_path_ids_encode_a_space_as_percent_20
    # ERPNext names often have spaces (and a naming series' "/"): %20 and %2F in the path, never "+".
    t = FakeTransport.new([[200, {}, '{"invoice":{}}'], [200, {}, '{"balance":{}}']])
    c = Hadirchat::Client.new('k', 's', transport: t)
    c.accounting.get_accounting_invoice(7, 'SINV/2026/0001')
    c.accounting.get_accounting_balance(7, 'Ali Co+1')
    assert_includes t.calls[0][1], '/invoices/SINV%2F2026%2F0001'
    assert_includes t.calls[1][1], '/customers/Ali%20Co%2B1/balance'
  end

  def test_accounting_customer_search_sends_one_filter
    t = FakeTransport.new([[200, {}, '{"customers":[]}']])
    Hadirchat::Client.new('k', 's', transport: t).accounting.find_accounting_customers(7, phone: '+966500000009')
    assert_includes t.calls[0][1], '?phone=%2B966500000009'
    refute_includes t.calls[0][1], 'email'
  end

  def test_query_signed_and_reads_have_no_key
    t = FakeTransport.new([[200, {}, '{"events":[]}']])
    Hadirchat::Client.new('k', 'test-secret', transport: t).commerce.commerce_events(limit: 10)
    _, url, headers, = t.calls[0]
    assert url.end_with?('/api/v1/hadir/commerce/events?limit=10')
    assert_equal hm('test-secret', "#{headers['X-Hadir-Timestamp']}.GET./api/v1/hadir/commerce/events?limit=10."), headers['X-Hadir-Signature']
    refute headers.key?('Idempotency-Key')
  end

  def test_retries_keep_the_key_and_sign_again
    clock = (1_700_000_000..1_700_000_010).each
    t = FakeTransport.new([Errno::ECONNRESET.new, [503, {}, '{}'], [429, { 'Retry-After' => '1' }, '{}'], [200, {}, '{}']])
    Hadirchat::Client.new('k', 's', transport: t, sleep: ->(_) {}, clock: -> { clock.next }).commerce.put_order('A-1', { status: 'shipped' }, idempotency_key: 'order-A-1-v2')
    assert_equal 4, t.calls.size
    assert_equal ['order-A-1-v2'], t.calls.map { |c| c[2]['Idempotency-Key'] }.uniq
    assert_equal 4, t.calls.map { |c| c[2]['X-Hadir-Signature'] }.uniq.size
  end

  def test_refusals_raise_without_retrying_4xx
    t = FakeTransport.new([[422, {}, JSON.generate(error: { code: 'outside_window', message: 'x', message_en: 'The reply window has closed.', details: { conversation_id: 1842 } })]])
    e = assert_raises(Hadirchat::Error) { Hadirchat::Client.new('k', 's', transport: t).messaging.send_message({ conversation_id: 1842, text: 'مرحبا' }) }
    assert_equal 'outside_window', e.code
    assert_equal 422, e.status
    assert_equal({ 'conversation_id' => 1842 }, e.details)
    assert_equal 1, t.calls.size
  end

  def test_webhook_verification
    body = '{"event":"order.cod_confirmed","data":{"note":"تم"}}'
    ts = Time.now.to_i.to_s
    sig = Hadirchat::Signer.webhook('cb', ts, body)
    assert Hadirchat::Webhook.verify(body, ts, sig, 'cb')
    refute Hadirchat::Webhook.verify("#{body} ", ts, sig, 'cb')
    old = (ts.to_i - 600).to_s
    refute Hadirchat::Webhook.verify(body, old, Hadirchat::Signer.webhook('cb', old, body), 'cb')
    assert_equal 'order.cod_confirmed', Hadirchat::Webhook.construct_event(body, ts, sig, 'cb')['event']
    assert_raises(Hadirchat::Error) { Hadirchat::Webhook.construct_event(body, ts, 'sha256=00', 'cb') }
  end
  # 0.2.0: an automation key («مفتاح الأتمتة») is bearer only — no secret, no signature headers.
  def test_automation_key_sends_the_bearer_alone
    t = FakeTransport.new([[201, {}, '{"message":{"id":1}}']])
    Hadirchat::Client.new('hdr_test_auto', transport: t).messaging.send_message({ conversation_id: 7, text: 'hi' })
    h = t.calls[0][2]
    assert_equal 'Bearer hdr_test_auto', h['Authorization']
    refute h.key?('X-Hadir-Signature')
    refute h.key?('X-Hadir-Timestamp')
    assert h.key?('Idempotency-Key')
  end

  def test_signed_key_still_signs
    t = FakeTransport.new([[200, {}, '{"ok":true}']])
    Hadirchat::Client.new('hdr_test_key', 'test-secret', transport: t).messaging.messaging_ping
    assert_match(/\Asha256=[0-9a-f]{64}\z/, t.calls[0][2]['X-Hadir-Signature'])
  end
end
