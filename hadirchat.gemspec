Gem::Specification.new do |s|
  s.name        = 'hadirchat'
  s.version     = '0.1.1'
  s.summary     = 'Official Ruby SDK for the Hadir Chat API v1'
  s.description = 'Commerce and messaging for Hadir Chat: signing, safe retries with the same Idempotency-Key, webhook verification.'
  s.authors     = ['Hadir Chat']
  s.license     = 'MIT'
  s.homepage    = 'https://hadir.chat/en/developers/sdks'
  s.files       = Dir['lib/**/*.rb'] + Dir['spec/*'] + %w[README.md LICENSE CHANGELOG.md]
  s.required_ruby_version = '>= 2.7'
  s.metadata['rubygems_mfa_required'] = 'true'
  s.metadata['source_code_uri'] = 'https://github.com/alaa-hany-elsaid/hadir-ruby'
  s.metadata['changelog_uri'] = 'https://github.com/alaa-hany-elsaid/hadir-ruby/blob/main/CHANGELOG.md'
end
