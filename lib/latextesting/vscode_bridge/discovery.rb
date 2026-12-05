# frozen_string_literal: true

module LatexTesting
  module VSCodeBridge
    # Serializes the framework's discovered fixtures for VS Code.
    module Discovery
      module_function

      def serialize(fixtures, project_root)
        fixtures.group_by(&:definition_file).map do |filename, file_fixtures|
          relative_path = Pathname(filename).relative_path_from(Pathname(project_root)).to_s
          {
            "id" => "file:#{relative_path}",
            "path" => relative_path,
            "fixtures" => file_fixtures.map do |fixture|
              serialize_fixture(fixture, relative_path)
            end
          }
        end
      end

      def serialize_fixture(fixture, relative_path)
        {
          "id" => VSCodeBridge.identifier("fixture", relative_path, fixture.name),
          "name" => fixture.name,
          "tests" => fixture.tests.map do |test|
            {
              "id" => VSCodeBridge.identifier("test", relative_path, fixture.name, test.name),
              "name" => test.name
            }
          end
        }
      end
    end
  end
end
