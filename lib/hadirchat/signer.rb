# frozen_string_literal: true

require 'openssl'

module Hadirchat
  # Hadir API v1 signatures.
  module Signer
    module_function

    # sha256=hex(HMAC-SHA256(signing_secret, "{timestamp}.{METHOD}.{path?query}.{raw body}"))
    def request(secret, timestamp, method, path_with_query, body)
      "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', secret, "#{timestamp}.#{method.to_s.upcase}.#{path_with_query}.#{body}")}"
    end

    # sha256=hex(HMAC-SHA256(webhook_secret, "{timestamp}.{raw body}"))
    def webhook(secret, timestamp, body)
      "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', secret, "#{timestamp}.#{body}")}"
    end
  end
end
