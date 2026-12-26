# frozen_string_literal: true

require 'json'
require 'openssl'

module Hadirchat
  # Verify a callback or event from Hadir. Use the raw body exactly as received;
  # drop repeats by the X-Hadir-Delivery header.
  module Webhook
    TOLERANCE_SECONDS = 300

    module_function

    def verify(raw_body, timestamp, signature, secret, tolerance: TOLERANCE_SECONDS, now: Time.now.to_i)
      return false if timestamp.nil? || signature.nil? || !timestamp.to_s.match?(/\A\d+\z/)
      return false if (now - timestamp.to_i).abs > tolerance

      expected = Signer.webhook(secret, timestamp, raw_body)
      expected.bytesize == signature.bytesize && OpenSSL.fixed_length_secure_compare(expected, signature)
    end

    def construct_event(raw_body, timestamp, signature, secret, tolerance: TOLERANCE_SECONDS)
      raise Error.new('signature_invalid', 401, 'The webhook signature does not match.') unless verify(raw_body, timestamp, signature, secret, tolerance: tolerance)

      JSON.parse(raw_body)
    rescue JSON::ParserError
      raise Error.new('invalid_json', 400, 'The webhook body is not valid JSON.')
    end
  end
end
