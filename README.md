# Hadir Chat Ruby SDK

Official Ruby SDK for the [Hadir Chat API v1](https://hadir.chat/en/developers): commerce (your own store or system) and
messaging (automation). It signs every request, retries writes safely with the same `Idempotency-Key`, and verifies the
callbacks and events Hadir sends you. Standard library only (Ruby 2.7+).

- Docs: <https://hadir.chat/en/developers> (Arabic: <https://hadir.chat/ar/developers>)
- Contract: `spec/hadir-v1.openapi.yaml` (the frozen `api-v1` contract; methods and models are generated from it)

## Install

```bash
gem install hadirchat
```

## Use

```ruby
require 'hadirchat'

hadir = Hadirchat::Client.new(ENV.fetch('HADIR_KEY'), ENV.fetch('HADIR_SECRET'))

hadir.commerce.commerce_ping

answer = hadir.commerce.put_order('A-1001', {
  status: 'processing',
  payment: { method: 'cod', status: 'unpaid' },
  customer: { name: 'سارة العتيبي', phone: '+966555000111' },
  items: [{ name: 'عطر عود ملكي 100 مل', quantity: 1, price: '100.00' }]
}, idempotency_key: 'order-A-1001-v1')
Hadirchat::Models::Order.from_h(answer['order']).status

hadir.messaging.send_message({ conversation_id: 1842, text: 'أهلًا سارة، طلبك خرج للتوصيل اليوم.' })
```

## Automation key or signed key

```ruby
# An automation key («مفتاح الأتمتة», Settings → API keys): bearer only, nothing is signed.
Hadirchat::Client.new(ENV.fetch("HADIR_KEY"))

# A messaging, commerce or accounting key with its signing secret: every call is signed.
Hadirchat::Client.new(ENV.fetch("HADIR_KEY"), ENV.fetch("HADIR_SECRET"))
```

## Fallback send and transfer messages

```ruby
# When WhatsApp's 24-hour window is closed and there is no template, ask for another channel.
hadir.messaging.send_message({ conversation_id: 1842, text: "طلبك جاهز.", fallback: true })

# Bank-transfer messages read by Hadir (needs the transfer_messages permission on the key).
page = hadir.messaging.list_transfer_messages(limit: 20)
```

## Accounting

Read invoices, balances and payments from the accounting systems connected to Hadir (Odoo, ERPNext, Daftra, Qoyod, Zoho Books) with an **accounting** key, and record a payment on an invoice with a write key. **Writes work for Odoo and ERPNext only, for now.**

```ruby
connections = hadir.accounting.list_accounting_connections["connections"]
odoo = connections.find { |c| c["system"] == "odoo" }
customer = hadir.accounting.find_accounting_customers(odoo["id"], phone: "+966555000111")["customers"].first
balance = hadir.accounting.get_accounting_balance(odoo["id"], customer["id"])["balance"]

# Always pass your own idempotency key for a payment, and reuse it on a retry:
# a 503 system_unavailable means it may have been written.
hadir.accounting.record_accounting_payment(odoo["id"], "881",
  { amount_minor: 35000, currency: "SAR", reference: "FT2612300001" }, idempotency_key: "bank-FT2612300001")
```

A payment may be any part of the open amount: more than it is refused as `payment_refused` with `details.reason` `amount_exceeds_due` and the open amount in `details.amount_due`. The answer also carries the invoice after the payment (`status`, `amount_due`). A retry with the same key returns the first answer unchanged. Events: `after` to page on from where you stopped, or `latest` for the newest N. Odoo, Zoho Books, Qoyod and Daftra ids are digits; an ERPNext id is the document name.

Docs: <https://hadir.chat/en/developers/accounting>

## Errors

Refusals raise `Hadirchat::Error`. Branch on `e.code` (`validation_failed`, `outside_window`, `template_daily_cap`, …);
`e.details`, `e.message_ar`, `e.message_en` and `e.retry_after` carry the rest. Every code:
<https://hadir.chat/en/developers/errors>.

## Retries

Writes always carry an `Idempotency-Key` (yours, or one per call). Network errors, `409`, `429` and `5xx` are retried up
to 3 times (`max_retries:`), with growing waits and `Retry-After`, signed again each time with the same key.

## Webhooks

```ruby
event = Hadirchat::Webhook.construct_event(request.raw_post, request.headers['X-Hadir-Timestamp'],
                                       request.headers['X-Hadir-Signature'], ENV.fetch('HADIR_WEBHOOK_SECRET'))
# Drop repeats by request.headers['X-Hadir-Delivery'].
```

## بالعربية

مكتبة رسمية لواجهة حاضر البرمجية (الإصدار الأول): التجارة (متجرك أو نظامك الخاص) والمراسلة (الأتمتة) والمحاسبة (الفواتير والأرصدة والدفعات؛ الكتابة حاليًا في Odoo وERPNext فقط). توقّع كل استدعاء،
وتعيد محاولة عمليات الكتابة بأمان بقيمة `Idempotency-Key` نفسها، وتتحقق من الإشعارات الراجعة والأحداث التي يرسلها حاضر.

- التوثيق بالعربية: <https://hadir.chat/ar/developers>
- كل رموز الأخطاء وطريقة حلها: <https://hadir.chat/ar/developers/errors>

## License

MIT
