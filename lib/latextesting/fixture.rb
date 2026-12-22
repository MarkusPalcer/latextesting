# frozen_string_literal: true

module LatexTesting
  # Compiles one LaTeX source once and runs its independently named tests.
  class Fixture
    attr_reader :name, :tests, :definition_file

    def initialize(name, output_dir:, input_dir:, definition_file:, build_callback: nil, build_timeout: nil)
      @name = name.to_s
      @output_dir = output_dir
      @input_dir = input_dir
      @definition_file = definition_file
      @build_callback = build_callback || ->(source, directory) { BuildCallbacks.latexmk(source, directory) }
      raise ArgumentError, "build_callback must respond to call" unless @build_callback.respond_to?(:call)

      @expect_compilation_failure = false
      @build_timeout = build_timeout
      @tests = []
      @test_names = []
      @output_pdf_path = File.join(File.dirname(@output_dir), "#{filesystem_name}.pdf")
    end

    # Name safe for use in file system paths (directory and file names).
    def filesystem_name
      LatexTesting.sanitize_filename(@name)
    end

    def test(name, &block)
      raise "test defined without code block" unless block

      add_test(name, block: block)
    end

    def manual_test(message)
      add_test(message, manual: true)
    end

    def file(value)
      @file = value
    end

    def build_timeout(value)
      @build_timeout = value
    end

    def expect_compilation_failure
      @expect_compilation_failure = true
    end

    def requires_log(snippet)
      test("Log contains '#{snippet}'") do
        raise "Not found" unless log.include?(snippet)
      end
    end

    def execute(options = {}, tests: @tests, **run_options)
      options = options.merge(run_options)
      output = options.fetch(:output, :verbose)
      if tests.empty?
        print_fixture_summary(tests) if output == :fixture
        return true
      end

      puts "  #{@name}" if output == :verbose
      @resolved_build_timeout = Duration.to_seconds(options[:build_timeout] || @build_timeout)
      Dir.mktmpdir("latex-testing-") { |temp_dir| execute_tests_in(temp_dir, tests, options) }

      print_fixture_summary(tests) if output == :fixture
      tests.none? { |test| test.result == :failed }
    end

    private

    def add_test(name, block: nil, manual: false)
      name = name.to_s
      raise ArgumentError, "duplicate test name '#{name}' in fixture '#{@name}'" if @test_names.include?(name)

      test = Test.new(name, fixture: self, block: block, manual: manual)
      @test_names << name
      @tests << test
      test
    end

    def execute_tests_in(temp_dir, tests, options)
      failure_message, log_path = build(temp_dir)
      return fail_tests(tests, failure_message, options.fetch(:output, :verbose)) if failure_message

      execution = Assertion::Execution.new(
        temp_dir,
        @file,
        output_pdf_path: @output_pdf_path,
        log_path: log_path,
        user_interaction: options[:user_interaction]
      )
      tests.each { |test| test.execute(execution, output: options.fetch(:output, :verbose)) }
    end

    def build(temp_dir)
      builder = Builder.new(
        name: @name,
        file: @file,
        input_dir: @input_dir,
        output_dir: @output_dir,
        output_pdf_path: @output_pdf_path,
        expect_compilation_failure: @expect_compilation_failure,
        build: @build_callback,
        build_timeout: @resolved_build_timeout
      )
      [builder.build(temp_dir), builder.log_path]
    end

    def fail_tests(tests, message, output)
      tests.each { |test| test.fail(message, output: output) }
    end

    def print_fixture_summary(tests)
      passed = tests.count { |test| test.result == :passed }
      failed = tests.count { |test| test.result == :failed }
      skipped = tests.count { |test| test.result == :manual_test_skipped }
      puts "#{@name}: #{GREEN}#{passed} passed#{RESET}, " \
           "#{RED}#{failed} failed#{RESET}, " \
           "#{YELLOW}#{skipped} skipped#{RESET}"
    end
  end
end
