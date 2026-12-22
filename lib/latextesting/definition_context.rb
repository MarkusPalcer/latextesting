# frozen_string_literal: true

module LatexTesting
  # Evaluates declaration files while resolving fixture paths relative to them.
  class DefinitionContext
    attr_reader :filename, :fixtures

    def initialize(filename, fixtures, project_root: PROJECT_ROOT, output_dir: OUT_DIR, build_callback: nil)
      @filename = File.expand_path(filename)
      @fixtures = fixtures
      @project_root = Pathname(project_root).expand_path
      @output_dir = Pathname(output_dir).absolute? ? Pathname(output_dir) : @project_root.join(output_dir)
      @build_callback = build_callback
    end

    def fixture(name, &block)
      raise "fixture defined without data" unless block

      fixture = build_fixture(name)
      LatexTesting.register_fixture(fixture)
      @fixtures << fixture
      fixture.instance_eval(&block)
      raise ArgumentError, "fixture '#{fixture.name}' has no tests" if fixture.tests.empty?

      fixture
    end

    private

    def build_fixture(name)
      base_dir = output_base
      Fixture.new(
        name,
        output_dir: File.join(base_dir, LatexTesting.sanitize_filename(name)),
        input_dir: File.dirname(@filename),
        definition_file: @filename,
        build_callback: @build_callback
      )
    end

    def output_base
      relative_path = Pathname(@filename).relative_path_from(@project_root)

      relative_path = relative_path.sub(/\.rb\z/, "")
      @output_dir.join(relative_path).to_s
    end
  end
end
