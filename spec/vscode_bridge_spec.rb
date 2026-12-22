# frozen_string_literal: true

require_relative "../lib/latextesting/vscode_bridge"

require "json"
require "open3"
require "rbconfig"

# rubocop:disable Metrics/BlockLength
RSpec.describe LatexTesting::VSCodeBridge do
  before do
    LatexTesting.instance_variable_set(:@parsed_files, {})
    LatexTesting.instance_variable_set(:@fixtures, {})
  end

  it "discovers definition files, fixtures, and tests with stable identifiers" do
    Dir.mktmpdir do |directory|
      definitions = File.join(directory, "test", "unit")
      FileUtils.mkdir_p(definitions)
      File.write(File.join(definitions, "fixture.tex"), "")
      File.write(File.join(definitions, "tests.rb"), <<~RUBY)
        fixture "Geometry" do
          file "fixture.tex"
          test("Has one page") {}
          manual_test "Looks correct"
        end
      RUBY

      request = request_for(directory, "operation" => "discover")
      response = described_class.handle(request, build_callback: build_callback)
      file = response.fetch("files").first
      fixture = file.fetch("fixtures").first

      expect(file.fetch("path")).to eq("test/unit/tests.rb")
      expect(fixture.fetch("name")).to eq("Geometry")
      expect(fixture.fetch("id")).to start_with("fixture:")
      expect(fixture.fetch("tests").map { |test| test.fetch("name") })
        .to eq(["Has one page", "Looks correct"])
      expect(fixture.fetch("tests").map { |test| test.fetch("id") })
        .to all(start_with("test:"))
      expect(described_class.handle(request, build_callback: build_callback)).to eq(response)
    end
  end

  it "runs selected tests once per fixture and returns pass, fail, skip, and captured output" do
    Dir.mktmpdir do |directory|
      write_definitions(directory)
      callback = build_callback
      build_count = 0
      allow(callback).to receive(:call).and_wrap_original do |original, *args|
        build_count += 1
        original.call(*args)
      end
      fixture = described_class.handle(
        request_for(directory, "operation" => "discover"),
        build_callback: callback
      ).dig("files", 0, "fixtures", 0)
      ids = [fixture.fetch("id"), *fixture.fetch("tests").map { |test| test.fetch("id") }]

      response = described_class.handle(
        request_for(directory, "operation" => "run", "ids" => ids),
        build_callback: callback
      )

      expect(response.fetch("tests").map { |test| test.fetch("result") })
        .to eq(%w[passed failed skipped])
      expect(response.fetch("tests")[1].fetch("message")).to include("expected failure")
      expect(response.fetch("fixtures").first.fetch("output")).to include("fixture output")
      expect(response.fetch("fixtures").first.fetch("output")).not_to include("PASS")
      expect(response.fetch("tests").map { |test| test.fetch("id") }).to eq(ids.drop(1))
      expect(build_count).to eq(1)
    end
  end

  it "rejects unknown selected identifiers" do
    Dir.mktmpdir do |directory|
      write_definitions(directory)

      expect do
        described_class.handle(
          request_for(directory, "operation" => "run", "ids" => ["missing"]),
          build_callback: build_callback
        )
      end.to raise_error(ArgumentError, /unknown test item/)
    end
  end

  it "runs a single selected test without including its fixture's other tests" do
    Dir.mktmpdir do |directory|
      write_definitions(directory)
      selected_id = test_id(directory, "Fail")

      response = described_class.handle(
        request_for(directory, "operation" => "run", "ids" => [selected_id]),
        build_callback: build_callback
      )

      expect(response.fetch("tests").map { |test| test.fetch("name") }).to eq(["Fail"])
      expect(response.fetch("tests").first.fetch("result")).to eq("failed")
    end
  end

  it "writes a clean JSON response from the executable bridge" do
    Dir.mktmpdir do |directory|
      script = File.expand_path("../vscode/bin/bridge.rb", __dir__)
      library = File.expand_path("../lib", __dir__)
      request = request_for(directory, "operation" => "discover")

      stdout, stderr, status = Open3.capture3(
        RbConfig.ruby,
        "-I#{library}",
        script,
        stdin_data: JSON.generate(request)
      )

      expect(status).to be_success
      expect(stderr).to be_empty
      expect(JSON.parse(stdout)).to eq("files" => [])
    end
  end

  it "rejects an unsupported operation" do
    Dir.mktmpdir do |directory|
      expect do
        described_class.handle(request_for(directory, "operation" => "bogus"), build_callback: build_callback)
      end.to raise_error(ArgumentError, /unsupported operation/)
    end
  end

  it "resolves an absolute path without joining the project root" do
    absolute = "/tmp/absolute/tests.rb"
    expect(described_class.resolve_path("/project", absolute)).to eq(absolute)
    expect(described_class.resolve_path("/project", "relative/tests.rb")).to eq("/project/relative/tests.rb")
  end

  it "rejects a non-array selection" do
    Dir.mktmpdir do |directory|
      write_definitions(directory)
      selection = LatexTesting::VSCodeBridge::Selection.new([], directory)

      expect { selection.tests("not an array") }
        .to raise_error(ArgumentError, /ids must be an Array/)
    end
  end

  it "rejects an unknown LatexTesting result name" do
    expect do
      LatexTesting::VSCodeBridge::RunRequest.send(:result_name, :weird)
    end.to raise_error(RuntimeError, /unknown LatexTesting result/)
  end

  it "rejects an unknown LatexTesting result name" do
    expect do
      LatexTesting::VSCodeBridge::RunRequest.send(:result_name, :weird)
    end.to raise_error(RuntimeError, /unknown LatexTesting result/)
  end

  it "includes the fixture id and serialized test in a run result" do
    Dir.mktmpdir do |directory|
      write_definitions(directory)
      discovery = described_class.handle(request_for(directory, "operation" => "discover"),
                                         build_callback: build_callback)
      fixture = discovery.fetch("files").first.fetch("fixtures").first
      ids = fixture.fetch("tests").map { |test| test.fetch("id") }

      response = described_class.handle(
        request_for(directory, "operation" => "run", "ids" => ids),
        build_callback: build_callback
      )

      expect(response.fetch("fixtures").first.fetch("id")).to eq(fixture.fetch("id"))
      expect(response.fetch("tests").first.fetch("fixture_id")).to eq(fixture.fetch("id"))
      expect(response.fetch("tests").first.fetch("id")).to start_with("test:")
      expect(response.fetch("tests").first.fetch("name")).to eq("Pass")
    end
  end

  it "expands a fixture id to all of its tests" do
    Dir.mktmpdir do |directory|
      write_definitions(directory)
      discovery = described_class.handle(request_for(directory, "operation" => "discover"),
                                         build_callback: build_callback)
      fixture_id = discovery.fetch("files").first.fetch("fixtures").first.fetch("id")

      response = described_class.handle(
        request_for(directory, "operation" => "run", "ids" => [fixture_id]),
        build_callback: build_callback
      )

      expect(response.fetch("tests").map { |test| test.fetch("name") }).to eq(%w[Pass Fail Manual])
    end
  end

  it "runs all tests when no ids are selected" do
    Dir.mktmpdir do |directory|
      write_definitions(directory)

      response = described_class.handle(
        request_for(directory, "operation" => "run", "ids" => []),
        build_callback: build_callback
      )

      expect(response.fetch("tests").map { |test| test.fetch("name") }).to eq(%w[Pass Fail Manual])
      expect(response.fetch("fixtures").length).to eq(1)
    end
  end

  it "serializes files grouped by definition file" do
    Dir.mktmpdir do |directory|
      write_definitions(directory)
      response = described_class.handle(request_for(directory, "operation" => "discover"),
                                        build_callback: build_callback)
      file = response.fetch("files").first

      expect(file.fetch("id")).to eq("file:test/tests.rb")
      expect(file.fetch("path")).to eq("test/tests.rb")
    end

    Dir.mktmpdir do |directory|
      FileUtils.mkdir_p(File.join(directory, "test"))
      File.write(File.join(directory, "test", "fixture.tex"), "")
      File.write(File.join(directory, "test", "tests.rb"), <<~RUBY)
        fixture "A" do
          file "fixture.tex"
          test("one") {}
        end
      RUBY
      File.write(File.join(directory, "test", "other_tests.rb"), <<~RUBY)
        fixture "B" do
          file "fixture.tex"
          test("two") {}
        end
      RUBY

      response = described_class.handle(request_for(directory, "operation" => "discover"),
                                        build_callback: build_callback)
      paths = response.fetch("files").map { |file| file.fetch("path") }
      expect(paths.sort).to eq(["test/other_tests.rb", "test/tests.rb"])
    end
  end

  def request_for(directory, values = {})
    {
      "project_root" => directory,
      "test_root" => "test",
      "output_dir" => "out"
    }.merge(values)
  end

  def write_definitions(directory)
    FileUtils.mkdir_p(File.join(directory, "test"))
    File.write(File.join(directory, "test", "fixture.tex"), "")
    File.write(File.join(directory, "test", "tests.rb"), <<~RUBY)
      fixture "Bridge fixture" do
        file "fixture.tex"
        test("Pass") { puts "fixture output" }
        test("Fail") { raise "expected failure" }
        manual_test "Manual"
      end
    RUBY
  end

  def build_callback
    lambda do |_source, temp_dir|
      File.write(File.join(temp_dir, "fixture.pdf"), "pdf")
      File.write(File.join(temp_dir, "fixture.log"), "log")
      { success: true, pdf_filename: "fixture.pdf", log_filename: "fixture.log" }
    end
  end

  def fixture_id(directory)
    described_class.handle(
      request_for(directory, "operation" => "discover"),
      build_callback: build_callback
    ).dig("files", 0, "fixtures", 0, "id")
  end

  def test_id(directory, name)
    discovery_for(directory).dig("files", 0, "fixtures", 0, "tests")
                            .find { |test| test.fetch("name") == name }
                            .fetch("id")
  end

  def discovery_for(directory)
    described_class.handle(
      request_for(directory, "operation" => "discover"),
      build_callback: build_callback
    )
  end
end
# rubocop:enable Metrics/BlockLength
