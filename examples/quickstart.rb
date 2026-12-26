# ruby examples/quickstart.rb   (HADIR_KEY and HADIR_SECRET in the environment)
require_relative '../lib/hadirchat'

hadir = Hadirchat::Client.new(ENV.fetch('HADIR_KEY', ''), ENV.fetch('HADIR_SECRET', ''), base_url: ENV.fetch('HADIR_BASE_URL', Hadirchat::BASE_URL))
begin
  p hadir.commerce.commerce_ping
  p hadir.commerce.put_order('A-1001', {
    number: 'A-1001', status: 'processing', currency: 'SAR', totals: { total: '120.00' },
    payment: { method: 'cod', status: 'unpaid' },
    customer: { id: 'c-9', name: 'سارة العتيبي', phone: '+966555000111' },
    items: [{ id: 'l1', name: 'عطر عود ملكي 100 مل', quantity: 1, price: '100.00' }]
  }, idempotency_key: 'order-A-1001-v1')
rescue Hadirchat::Error => e
  abort "#{e.status} #{e.code}: #{e.message}"
end
