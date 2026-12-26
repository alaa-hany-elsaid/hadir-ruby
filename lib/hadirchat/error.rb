# frozen_string_literal: true

module Hadirchat
  # A refusal from the Hadir API (or a network failure after the retries).
  # Branch on #code (e.g. "validation_failed", "outside_window"), never on the message.
  class Error < StandardError
    attr_reader :code, :status, :message_ar, :message_en, :details, :retry_after

    def initialize(code, status, message, message_ar: nil, message_en: nil, details: nil, retry_after: nil)
      super(message)
      @code = code
      @status = status
      @message_ar = message_ar
      @message_en = message_en
      @details = details
      @retry_after = retry_after
    end
  end
end
