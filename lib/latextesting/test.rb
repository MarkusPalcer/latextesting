# frozen_string_literal: true

module LatexTesting
  # Represents one named fact checked against a compiled fixture.
  class Test
    attr_reader :name, :fixture, :result, :failure_message

    def initialize(name, fixture:, block:, manual: false)
      @name = name.to_s
      @fixture = fixture
      @block = block
      @manual = manual
    end

    def execute(execution, output: :verbose)
      print "    #{@name} - " if output == :verbose
      @failure_message = nil
      report_result(execute_block(execution), output)
      true
    rescue RSpec::Expectations::ExpectationNotMetError, StandardError => e
      message = @manual ? e.message : "#{@name}: #{e.message}"
      fail(message, prefix: false, output: output)
    end

    def fail(message, prefix: true, output: :verbose)
      print "    #{@name} - " if prefix && output == :verbose
      @result = :failed
      @failure_message = message
      case output
      when :verbose
        puts "#{RED}FAIL#{RESET}: #{message}"
      when :test
        puts "#{RED}FAIL#{RESET}"
      when :short
        print "#{RED}F#{RESET}"
      end
      false
    end

    private

    def execute_block(execution)
      return execution.manual_test(@name) if @manual

      execution.instance_exec(&@block)
    end

    def report_result(result, output)
      case result
      when :manual_test_skipped
        print_result(YELLOW, "MANUAL TEST SKIPPED", :manual_test_skipped, output, "SKIP", "S")
      when :manual_test_passed
        print_result(GREEN, "PASSED", :passed, output, "PASS", ".")
      else
        print_result(GREEN, "PASS", :passed, output, "PASS", ".")
      end
    end

    def print_result(color, message, result, output, status, short_status)
      @result = result
      case output
      when :verbose
        puts "#{color}#{message}#{RESET}"
      when :test
        puts "#{color}#{status}#{RESET}"
      when :short
        print "#{color}#{short_status}#{RESET}"
      end
    end
  end
end
