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
    UNIT_MULTIPLIER = { "s" => 1, "m" => 60, "h" => 3600 }.freeze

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

      total = str.scan(/(\d+)\s*([smh])/).sum { |num, unit| UNIT_MULTIPLIER[unit] * num.to_i }

      raise ArgumentError, "Invalid duration string: #{str.inspect}" if total.zero?

      total
    end
  end
end
