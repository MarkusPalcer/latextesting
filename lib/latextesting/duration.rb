# frozen_string_literal: true

module LatexTesting
  # Parses build-timeout specifications into seconds.
  #
  # Accepts:
  #   Integer  -> treated as seconds
  #   String   -> "30s", "5m", "1h", "90" (plain number = seconds), "1m30s"
  #   nil      -> DEFAULT_BUILD_TIMEOUT
  module Duration
    module_function

    DEFAULT_BUILD_TIMEOUT = 120 # seconds

    def to_seconds(value)
      case value
      when Integer
        value
      when String
        parse_string(value)
      when nil
        DEFAULT_BUILD_TIMEOUT
      else
        raise ArgumentError, "build_timeout must be an Integer (seconds) or a duration String, got #{value.class}"
      end
    end

    def parse_string(str)
      str = str.strip
      return str.to_i if str.match?(/\A\d+\z/)

      total = 0
      str.scan(/(\d+)\s*([smh])/) do |num, unit|
        total += case unit
                 when "s" then num.to_i
                 when "m" then num.to_i * 60
                 when "h" then num.to_i * 3600
                 end
      end

      raise ArgumentError, "Invalid duration string: #{str.inspect}" if total.zero?

      total
    end
  end
end
