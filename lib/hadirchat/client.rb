# frozen_string_literal: true

require 'json'
require 'net/http'
require 'securerandom'
require 'uri'

module Hadirchat
  VERSION = '0.2.0'
  BASE_URL = 'https://app.hadir.chat'

  # The Hadir API v1 client. Every call is signed; every write carries an
  # Idempotency-Key and is retried on network errors, 409, 429 and 5xx, signed
  # again each time with the SAME key, so a retry never runs twice.
  class Client
    # accounting: invoices, balances and payments from the connected accounting systems; writes work for Odoo and ERPNext only.
    attr_reader :commerce, :messaging, :accounting

    NETWORK_ERRORS = [IOError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError, SocketError].freeze

    # transport: ->(method, url, headers, body) { [status, headers, body] }
    def initialize(key, secret = nil, base_url: BASE_URL, max_retries: 3, timeout: 30, transport: nil, sleep: ->(s) { Kernel.sleep(s) }, clock: -> { Time.now.to_i })
      @key = key
      # An automation key («مفتاح الأتمتة») is bearer only: no secret, nothing signed.
      @secret = secret.nil? || secret.to_s.empty? ? nil : secret
      @base_url = base_url.chomp('/')
      @max_retries = max_retries
      @timeout = timeout
      @transport = transport || method(:net_http)
      @sleep = sleep
      @clock = clock
      @commerce = Commerce.new(self)
      @messaging = Messaging.new(self)
      @accounting = Accounting.new(self)
    end

    # One call (signed when the client has a secret). path is relative to /api/v1/hadir, e.g. "/commerce/orders/A-1001".
    def request(method, path, body = nil, query = nil, idempotency_key = nil)
      method = method.to_s.upcase
      q = (query || {}).compact
      full = "/api/v1/hadir#{path}#{q.empty? ? '' : "?#{URI.encode_www_form(q)}"}"
      raw = body.nil? ? '' : JSON.generate(body)
      write = %w[POST PUT PATCH].include?(method)
      key = idempotency_key || (write ? "sdk-ruby-#{SecureRandom.hex(12)}" : nil)
      attempts = [1, @max_retries + 1].max
      attempt = 0
      loop do
        attempt += 1
        ts = @clock.call.to_s
        headers = {
          'Authorization' => "Bearer #{@key}", 'Content-Type' => 'application/json', 'Accept' => 'application/json',
          'User-Agent' => "hadir-ruby/#{VERSION}"
        }
        if @secret
          headers['X-Hadir-Timestamp'] = ts
          headers['X-Hadir-Signature'] = Signer.request(@secret, ts, method, full, raw)
        end
        headers['Idempotency-Key'] = key if key
        begin
          status, res_headers, res_body = @transport.call(method, "#{@base_url}#{full}", headers, raw.empty? ? nil : raw)
        rescue *NETWORK_ERRORS => e
          raise Error.new('network', 0, "Could not reach the Hadir API: #{e.message}") if attempt >= attempts

          @sleep.call(backoff(attempt, nil))
          next
        end
        return res_body.to_s.empty? ? {} : JSON.parse(res_body) if status < 400

        ra = res_headers.transform_keys(&:downcase)['retry-after'].to_s
        retry_after = ra.match?(/\A\d+\z/) ? ra.to_i : nil
        if attempt < attempts && (status == 409 || status == 429 || status >= 500)
          @sleep.call(backoff(attempt, retry_after))
          next
        end
        err = (JSON.parse(res_body.to_s)['error'] rescue nil) || {}
        raise Error.new(err['code'] || "http_#{status}", status, err['message'] || err['message_en'] || "HTTP #{status}",
                        message_ar: err['message_ar'], message_en: err['message_en'], details: err['details'], retry_after: retry_after)
      end
    end

    private

    def backoff(attempt, retry_after)
      return [retry_after, 60].min.to_f if retry_after

      [2**(attempt - 1), 30].min + (rand / 4)
    end

    def net_http(method, url, headers, body)
      uri = URI(url)
      req = Net::HTTPGenericRequest.new(method, !body.nil?, true, uri.request_uri, headers)
      req.body = body if body
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https', open_timeout: @timeout, read_timeout: @timeout) do |http|
        res = http.request(req)
        [res.code.to_i, res.each_header.to_h, res.body]
      end
    end
  end
end
