# frozen_string_literal: true

# Registers fixture definitions and executes selected tests.
module LatexTesting
  DEFINITION_FILE_PATTERNS = %w[
    **/*tests.rb
    **/*test.rb
    **/test.rb
    **/tests.rb
  ].freeze
  OUTPUT_MODES = %i[verbose test fixture short quiet].freeze

  @parsed_files = {}
  @fixtures = {}

  class << self
    def parse_file(filename, project_root: PROJECT_ROOT, output_dir: OUT_DIR, build_callback: nil)
      filename = File.expand_path(filename)
      @parsed_files.fetch(filename) do
        parse_new_file(filename, project_root: project_root, output_dir: output_dir, build_callback: build_callback)
      end
    end

    def register_fixture(fixture)
      if @fixtures.key?(fixture.name)
        existing = @fixtures.fetch(fixture.name)
        message = "duplicate fixture name '#{fixture.name}' in #{fixture.definition_file}"
        raise ArgumentError, "#{message} (already defined in #{existing.definition_file})"
      end

      @fixtures[fixture.name] = fixture
    end

    def scan(base_dir, project_root: PROJECT_ROOT, output_dir: OUT_DIR, build_callback: nil)
      definition_files(base_dir).flat_map do |filename|
        parse_file(
          filename,
          project_root: project_root,
          output_dir: output_dir,
          build_callback: build_callback
        )
      end
    end

    def run(options = nil, fixture: nil, test: nil, **run_options)
      options = (options || {}).merge(run_options)
      raise ArgumentError, "suite selection has been removed; use fixture" if options.key?(:suite)

      options = { output: :short, summary: true, failures: true }.merge(options)
      validate_options(options)
      validate_selection(fixture, test)

      selected_fixtures = select_fixtures(fixture, test)
      selected_fixtures.each do |selected|
        selected.execute(options, tests: tests_for(selected, test))
      end

      print "\n" if options[:output] == :short && selected_tests(selected_fixtures, test).any?
      print_failures(selected_fixtures, test) if options[:failures]
      print_summary(selected_fixtures, test) if options[:summary]
      write_report(options, selected_fixtures, test)
    end

    private

    def validate_options(options)
      unless OUTPUT_MODES.include?(options[:output])
        raise ArgumentError, "unsupported output mode: #{options[:output]}"
      end

      %i[summary failures].each do |option|
        next if [true, false].include?(options[option])

        raise ArgumentError, "#{option} must be true or false"
      end

      return unless options.key?(:build_timeout)

      Duration.to_seconds(options[:build_timeout])
    end

    def parse_new_file(filename, **context_options)
      fixtures = []
      @parsed_files[filename] = fixtures

      context = DefinitionContext.new(filename, fixtures, **context_options)
      context.instance_eval(File.read(filename), filename)

      fixtures
    rescue StandardError
      rollback_parse(filename, fixtures)
      raise
    end

    def rollback_parse(filename, fixtures)
      fixtures.each { |fixture| @fixtures.delete(fixture.name) }
      @parsed_files.delete(filename)
    end

    def definition_files(base_dir)
      DEFINITION_FILE_PATTERNS.flat_map do |pattern|
        Dir.glob(File.join(base_dir.to_s, pattern))
      end.uniq.sort
    end

    def validate_selection(fixture, test)
      return unless fixture && test && !fixture.tests.include?(test)

      raise ArgumentError, "test does not belong to the selected fixture"
    end

    def select_fixtures(fixture, test)
      return [test.fixture] if test
      return [fixture] if fixture

      @fixtures.values
    end

    def tests_for(fixture, test)
      return [test] if test

      fixture.tests
    end

    def report_fixtures(fixtures, test)
      fixtures.filter_map do |fixture|
        tests = tests_for(fixture, test)
        { name: fixture.name, tests: tests } unless tests.empty?
      end
    end

    def selected_tests(fixtures, test)
      fixtures.flat_map { |selected| tests_for(selected, test) }
    end

    def print_failures(fixtures, test)
      failed_tests = fixtures.flat_map do |selected|
        tests_for(selected, test).filter_map do |test_case|
          next unless test_case.result == :failed

          message = test_case.failure_message.to_s
          detail = message.start_with?("#{test_case.name}: ") ? message : "#{test_case.name}: #{message}"
          "  #{selected.name} / #{detail}"
        end
      end
      return if failed_tests.empty?

      puts "#{RED}Failures:#{RESET}"
      failed_tests.each { |failure| puts "#{RED}#{failure}#{RESET}" }
    end

    def print_summary(fixtures, test)
      tests = selected_tests(fixtures, test)
      succeeded = tests.count { |test_case| test_case.result == :passed }
      failed = tests.count { |test_case| test_case.result == :failed }
      skipped = tests.count { |test_case| test_case.result == :manual_test_skipped }
      executed = succeeded + failed
      rate = if executed.zero?
               "n/a"
             else
               color = failed.zero? ? GREEN : RED
               "#{color}#{(100.0 * succeeded / executed).round}%#{RESET}"
             end

      puts "#{summary_count(succeeded, 'test', 'succeeded', GREEN)}, " \
           "#{summary_count(failed, 'test', 'failed', RED)}, " \
           "#{summary_count(skipped, 'test', 'skipped', YELLOW)} " \
           "(#{rate} success rate)"
    end

    def count_label(count, noun)
      "#{count} #{noun}#{'s' unless count == 1}"
    end

    def summary_count(count, noun, outcome, color)
      "#{color}#{count_label(count, noun)} #{outcome}#{RESET}"
    end

    def write_report(options, fixtures, test)
      filename = options[:junit_report] || "testresults.xml"
      JUnitReport.write(filename, report_fixtures(fixtures, test))
    end
  end
end
