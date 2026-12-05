# frozen_string_literal: true

require_relative "selection"

module LatexTesting
  module VSCodeBridge
    # Executes selected framework tests and serializes their outcomes.
    module RunRequest
      module_function

      def call(request, fixtures, project_root)
        selections = Selection.new(fixtures, project_root).tests(request.fetch("ids", []))
        results = fixtures.filter_map do |fixture|
          selected = selections.fetch(fixture)
          next if selected.empty?

          serialize_fixture_run(fixture, selected, project_root)
        end
        { "fixtures" => results.map { |result| result.fetch("fixture") },
          "tests" => results.flat_map { |result| result.fetch("tests") } }
      end

      def serialize_fixture_run(fixture, selected, project_root)
        _, output = VSCodeBridge.capture_stdout do
          fixture.execute({ output: :quiet }, tests: selected)
        end
        relative_path = relative_definition_path(fixture, project_root)
        fixture_id = VSCodeBridge.identifier("fixture", relative_path, fixture.name)
        fixture_result(fixture, selected, relative_path, fixture_id, output)
      end

      def fixture_result(fixture, selected, relative_path, fixture_id, output)
        tests = selected.map { |test| serialize_test(test, fixture, relative_path, fixture_id) }
        { "fixture" => { "id" => fixture_id, "output" => output }, "tests" => tests }
      end

      def relative_definition_path(fixture, project_root)
        Pathname(fixture.definition_file).relative_path_from(Pathname(project_root)).to_s
      end

      def serialize_test(test, fixture, relative_path, fixture_id)
        {
          "id" => VSCodeBridge.identifier("test", relative_path, fixture.name, test.name),
          "fixture_id" => fixture_id,
          "name" => test.name,
          "result" => result_name(test.result),
          "message" => test.failure_message
        }
      end

      def result_name(result)
        case result
        when :passed then "passed"
        when :failed then "failed"
        when :manual_test_skipped then "skipped"
        else
          raise "unknown LatexTesting result: #{result.inspect}"
        end
      end
    end
  end
end
