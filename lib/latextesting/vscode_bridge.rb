# frozen_string_literal: true

require "digest"
require "tempfile"
require_relative "vscode_bridge/discovery"
require_relative "vscode_bridge/run_request"

module LatexTesting
  # JSON protocol used by the VS Code Test Explorer adapter.
  module VSCodeBridge
    module_function

    def handle(request, build_callback: nil)
      project_root = File.expand_path(request.fetch("project_root"))
      fixtures = scan(request, project_root, build_callback)
      dispatch(request, fixtures, project_root)
    end

    def scan(request, project_root, build_callback)
      test_root = resolve_path(project_root, request.fetch("test_root", "test"))
      output_dir = resolve_path(project_root, request.fetch("output_dir", "out"))
      capture_stdout do
        LatexTesting.scan(
          test_root,
          project_root: project_root,
          output_dir: output_dir,
          build_callback: build_callback
        )
      end.first
    end

    def dispatch(request, fixtures, project_root)
      return { "files" => Discovery.serialize(fixtures, project_root) } if request.fetch("operation") == "discover"
      return RunRequest.call(request, fixtures, project_root) if request.fetch("operation") == "run"

      raise ArgumentError, "unsupported operation: #{request["operation"].inspect}"
    end

    def capture_stdout
      Tempfile.create("latextesting-vscode-output-") do |file|
        original_stdout = $stdout
        $stdout = file
        result = yield
        file.flush
        file.rewind
        [result, file.read]
      ensure
        $stdout = original_stdout
      end
    end

    def resolve_path(root, path)
      Pathname(path).absolute? ? Pathname(path).to_s : File.join(root, path)
    end

    def identifier(kind, *parts)
      "#{kind}:#{Digest::SHA256.hexdigest(parts.join("\0"))}"
    end
  end
end
