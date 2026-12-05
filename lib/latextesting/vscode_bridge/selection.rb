# frozen_string_literal: true

module LatexTesting
  module VSCodeBridge
    # Expands selected VS Code item IDs to their fixture test objects.
    class Selection
      def initialize(fixtures, project_root)
        @fixtures = fixtures
        @items = {}
        @test_by_id = {}
        @id_by_test = {}
        index_fixtures(project_root)
      end

      def tests(ids)
        raise ArgumentError, "ids must be an Array" unless ids.is_a?(Array)

        selected_ids = ids.empty? ? @test_by_id.keys : ids.flat_map { |id| expand(id) }.uniq
        selected_lookup = selected_ids.to_h { |id| [id, true] }
        @fixtures.to_h do |fixture|
          selected = fixture.tests.select do |test|
            selected_lookup.key?(@id_by_test.fetch(test))
          end
          [fixture, selected]
        end
      end

      private

      def index_fixtures(project_root)
        @fixtures.each do |fixture|
          relative_path = relative_definition_path(fixture, project_root)
          file_id = "file:#{relative_path}"
          fixture_id = VSCodeBridge.identifier("fixture", relative_path, fixture.name)
          @items[file_id] ||= []
          @items[file_id].concat(fixture.tests)
          @items[fixture_id] = fixture.tests
          index_tests(fixture, relative_path)
        end
      end

      def relative_definition_path(fixture, project_root)
        Pathname(fixture.definition_file).relative_path_from(Pathname(project_root)).to_s
      end

      def index_tests(fixture, relative_path)
        fixture.tests.each do |test|
          id = VSCodeBridge.identifier("test", relative_path, fixture.name, test.name)
          @items[id] = [test]
          @test_by_id[id] = [fixture, test]
          @id_by_test[test] = id
        end
      end

      def expand(id)
        raise ArgumentError, "unknown test item: #{id}" unless @items.key?(id)
        return [id] if @test_by_id.key?(id)

        @items.fetch(id).map { |test| @id_by_test.fetch(test) }
      end
    end
  end
end
