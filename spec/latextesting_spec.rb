# frozen_string_literal: true

require "rexml/document"
require "stringio"

RSpec.describe LatexTesting do
  before do
    described_class.instance_variable_set(:@parsed_files, {})
    described_class.instance_variable_set(:@fixtures, {})
  end

  it "has a version number" do
    expect(LatexTesting::VERSION).not_to be nil
  end

  describe ".sanitize_filename" do
    it "replaces colon with underscore" do
      expect(LatexTesting.sanitize_filename("Integration: Multiple Child Types"))
        .to eq("Integration_ Multiple Child Types")
    end

    it "replaces Windows-invalid characters" do
      expect(LatexTesting.sanitize_filename('a<b>c"d|e?f*g'))
        .to eq("a_b_c_d_e_f_g")
    end

    it "replaces path separators" do
      expect(LatexTesting.sanitize_filename("a/b\\c"))
        .to eq("a_b_c")
    end

    it "replaces null bytes" do
      expect(LatexTesting.sanitize_filename("a\0b"))
        .to eq("a_b")
    end

    it "leaves safe names unchanged" do
      expect(LatexTesting.sanitize_filename("Normal Name"))
        .to eq("Normal Name")
    end
  end

  it "loads fixture and test classes without file or suite model classes" do
    expect(described_class::DefinitionContext).to be_a(Class)
    expect(described_class::Fixture).to be_a(Class)
    expect(described_class::Test).to be_a(Class)
    expect(described_class.const_defined?(:TestFile, false)).to be(false)
    expect(described_class.const_defined?(:TestSuite, false)).to be(false)
  end

  it "discovers fixtures across definition files without adding a file-level suite" do
    Dir.mktmpdir do |directory|
      File.write(File.join(directory, "fixture.tex"), "")
      File.write(File.join(directory, "one_tests.rb"), <<~RUBY)
        fixture "One" do
          file "fixture.tex"
          test "First fact" do
          end
        end
      RUBY
      File.write(File.join(directory, "two_tests.rb"), <<~RUBY)
        fixture "Two" do
          file "fixture.tex"
          test "Second fact" do
          end
        end
      RUBY

      fixtures = described_class.scan(directory)

      expect(fixtures.map(&:name)).to eq(%w[One Two])
      expect(fixtures.map { |fixture| fixture.tests.map(&:name) })
        .to eq([["First fact"], ["Second fact"]])
    end
  end

  it "runs a fixture with artifacts named by its build callback" do
    Dir.mktmpdir do |directory|
      callback = lambda do |_source, temp_dir|
        File.write(File.join(temp_dir, "custom-output.pdf"), "pdf")
        File.write(File.join(temp_dir, "custom-output.log"), "custom diagnostic")
        { success: true, pdf_filename: "custom-output.pdf", log_filename: "custom-output.log" }
      end
      fixture = create_fixture(directory, "Callback artifacts", build_callback: callback)
      fixture.requires_log("custom diagnostic")

      expect { expect(fixture.execute).to be(true) }
        .to output(/Log contains .*PASS/).to_stdout
      expect(File.read(File.join(directory, "Callback artifacts.pdf"))).to eq("pdf")
    end
  end

  it "uses the built-in latexmk callback when no custom callback is supplied" do
    Dir.mktmpdir do |directory|
      fixture = LatexTesting::Fixture.new(
        "Default callback",
        output_dir: File.join(directory, "Default callback"),
        input_dir: directory,
        definition_file: File.join(directory, "tests.rb")
      )
      File.write(File.join(directory, "fixture.tex"), "")
      fixture.file("fixture.tex")
      fixture.test("Built-in callback") {}
      expect(LatexTesting::BuildCallbacks).to receive(:latexmk) do |_source, temp_dir|
        File.write(File.join(temp_dir, "fixture.pdf"), "pdf")
        File.write(File.join(temp_dir, "fixture.log"), "log")
        { success: true, pdf_filename: "fixture.pdf", log_filename: "fixture.log" }
      end

      expect { expect(fixture.execute).to be(true) }.to output(/Built-in callback.*PASS/m).to_stdout
    end
  end

  it "fails tests with a clear error for malformed callback results" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Malformed callback", build_callback: ->(*) { true })
      test = fixture.test("Build result") {}

      expect { expect(fixture.execute).to be(false) }
        .to output(/Build result.*FAIL.*build callback.*Hash/m).to_stdout
      expect(test.failure_message).to include("build callback")
    end
  end

  it "rejects callback artifact paths that escape the temporary directory" do
    Dir.mktmpdir do |directory|
      callback = lambda do |_source, _temp_dir|
        { success: true, pdf_filename: "../outside.pdf", log_filename: "fixture.log" }
      end
      fixture = create_fixture(directory, "Unsafe artifact", build_callback: callback)
      test = fixture.test("Build result") {}

      expect { expect(fixture.execute).to be(false) }
        .to output(/Build result.*FAIL.*must stay inside the temporary output directory/m).to_stdout
      expect(test.failure_message).to include("temporary output directory")
    end
  end

  # rubocop:disable Metrics/BlockLength
  it "scans and runs using explicit roots from outside the working directory" do
    Dir.mktmpdir do |directory|
      project_root = File.join(directory, "project")
      unrelated_dir = File.join(directory, "unrelated")
      definitions = File.join(project_root, "test", "standalone")
      output_dir = File.join(project_root, "test-output")
      FileUtils.mkdir_p([definitions, unrelated_dir])
      File.write(File.join(definitions, "fixture.tex"), "")
      File.write(File.join(definitions, "tests.rb"), <<~RUBY)
        fixture "Standalone" do
          file "fixture.tex"
          test("Runs without the repository cwd") {}
        end
      RUBY
      callback = lambda do |_source, temp_dir|
        File.write(File.join(temp_dir, "independent.pdf"), "pdf")
        File.write(File.join(temp_dir, "independent.log"), "log")
        { success: true, pdf_filename: "independent.pdf", log_filename: "independent.log" }
      end
      report = File.join(directory, "results.xml")

      Dir.chdir(unrelated_dir) do
        fixtures = described_class.scan(
          definitions,
          project_root: project_root,
          output_dir: output_dir,
          build_callback: callback
        )
        expect(fixtures.map(&:name)).to eq(["Standalone"])
        described_class.run(
          output: :quiet,
          summary: false,
          failures: false,
          junit_report: report
        )
      end
      # rubocop:enable Metrics/BlockLength

      expect(File).to exist(File.join(output_dir, "test", "standalone", "tests", "Standalone.pdf"))
      expect(File).to exist(report)
    end
  end

  it "rejects fixture names duplicated across definition files" do
    Dir.mktmpdir do |directory|
      File.write(File.join(directory, "one_tests.rb"), <<~RUBY)
        fixture "Duplicate" do
          file "one.tex"
          test("First") {}
        end
      RUBY
      File.write(File.join(directory, "two_tests.rb"), <<~RUBY)
        fixture "Duplicate" do
          file "two.tex"
          test("Second") {}
        end
      RUBY

      expect { described_class.scan(directory) }
        .to raise_error(ArgumentError, /duplicate fixture name 'Duplicate'/)
    end
  end

  it "rejects duplicate test names within a fixture" do
    Dir.mktmpdir do |directory|
      filename = File.join(directory, "tests.rb")
      File.write(filename, <<~RUBY)
        fixture "Sample" do
          file "fixture.tex"
          test("Same fact") {}
          manual_test "Same fact"
        end
      RUBY

      expect { described_class.parse_file(filename) }
        .to raise_error(ArgumentError, /duplicate test name 'Same fact'/)
    end
  end

  it "runs only the selected fixture or selected test" do
    Dir.mktmpdir do |directory|
      first = create_fixture(directory, "First")
      selected_test = first.test("Selected") {}
      first.test("Other") {}
      second = create_fixture(directory, "Second")
      second.test("Second test") {}
      options = {
        out_folder: "out",
        output: :short,
        summary: false,
        failures: false,
        junit_report: File.join(directory, "testresults.xml")
      }

      expect(first).to receive(:execute).with(options, tests: first.tests)
      expect(second).not_to receive(:execute)
      described_class.run(options, fixture: first)

      expect(first).to receive(:execute).with(options, tests: [selected_test])
      expect(second).not_to receive(:execute)
      described_class.run(options, test: selected_test)
    end
  end

  it "rejects a test outside the selected fixture" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Fixture")
      test = fixture.test("First") {}
      other_fixture = create_fixture(directory, "Other")

      expect do
        described_class.run(fixture: other_fixture, test: test)
      end.to raise_error(ArgumentError, "test does not belong to the selected fixture")
    end
  end

  it "scopes failures and summary to the selected test" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Scoped")
      passing = fixture.test("Passing") {}
      failing = fixture.test("Failing") { raise "boom" }
      report = File.join(directory, "testresults.xml")

      output = capture_stdout do
        described_class.run({ output: :verbose, junit_report: report }, test: failing)
      end

      expect(output).to include("boom")
      expect(failing.result).to eq(:failed)
      expect(passing.result).to be_nil
      expect(fixture.tests.map(&:result)).to eq([nil, :failed])
    end
  end

  it "prints a trailing newline in short output only when tests were selected" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Trailing")
      fixture.test("Only test") {}
      report = File.join(directory, "testresults.xml")

      output = capture_stdout do
        described_class.run({ output: :short, junit_report: report }, fixture: fixture)
      end

      expect(output).to end_with("\n")
    end
  end

  it "rejects the removed suite selector explicitly" do
    expect { described_class.run(suite: Object.new) }
      .to raise_error(ArgumentError, "suite selection has been removed; use fixture")
  end

  it "writes individual fixture tests to JUnit and continues after a failure" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Suite & <group>")
      fixture.manual_test("The title is visible")
      fixture.test("Failure") { raise("actual & <text>") }
      fixture.test("After failure") { log }
      report = File.join(directory, "reports", "testresults.xml")

      expect { described_class.run({ output: :verbose, junit_report: report }, fixture: fixture) }
        .to output(/MANUAL TEST SKIPPED.*Failure - .*FAIL.*Failure: actual.*After failure - .*PASS/m).to_stdout

      document = REXML::Document.new(File.read(report))
      fixture_element = document.elements["testsuites/testsuite"]
      test_cases = fixture_element.get_elements("testcase")
      failure = test_cases[1].elements["failure"]

      expect(fixture_element.attributes["tests"]).to eq("3")
      expect(fixture_element.attributes["failures"]).to eq("1")
      expect(fixture_element.attributes["skipped"]).to eq("1")
      expect(fixture_element.attributes["name"]).to eq("Suite & <group>")
      expect(document.root.attributes["tests"]).to eq("3")
      expect(document.root.attributes["skipped"]).to eq("1")
      expect(test_cases.map { |test_case| test_case.attributes["name"] })
        .to eq(["The title is visible", "Failure", "After failure"])
      expect(test_cases.first.elements["skipped"]).not_to be_nil
      expect(failure.attributes["message"]).to eq("Failure: actual & <text>")
      expect(failure.text).to eq("Failure: actual & <text>")
      expect(fixture.tests.last.result).to eq(:passed)
    end
  end

  it "uses short output by default and prints failures before the summary" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Short output")
      fixture.test("Passed test") {}
      fixture.test("Failed test") { raise("failure details") }
      fixture.manual_test("Skipped test")
      report = File.join(directory, "testresults.xml")

      output = capture_stdout do
        described_class.run({ junit_report: report }, fixture: fixture)
      end

      expect(output).to start_with(
        "#{LatexTesting::GREEN}.#{LatexTesting::RESET}" \
        "#{LatexTesting::RED}F#{LatexTesting::RESET}" \
        "#{LatexTesting::YELLOW}S#{LatexTesting::RESET}\n"
      )
      expect(output).to include("#{LatexTesting::RED}Failures:#{LatexTesting::RESET}\n")
      expect(output).to include(
        "#{LatexTesting::RED}  Short output / Failed test: failure details#{LatexTesting::RESET}\n"
      )
      expect(output).to include(
        "#{LatexTesting::GREEN}1 test succeeded#{LatexTesting::RESET}, " \
        "#{LatexTesting::RED}1 test failed#{LatexTesting::RESET}, " \
        "#{LatexTesting::YELLOW}1 test skipped#{LatexTesting::RESET} " \
        "(#{LatexTesting::RED}50%#{LatexTesting::RESET} success rate)"
      )
      expect(output.index("Failures:")).to be < output.index("succeeded")
    end
  end

  it "prints only test statuses in test output mode" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Test output")
      fixture.test("Passed test") {}
      fixture.test("Failed test") { raise("failure details") }
      fixture.manual_test("Skipped test")
      report = File.join(directory, "testresults.xml")

      output = capture_stdout do
        described_class.run(
          { output: :test, summary: false, failures: false, junit_report: report },
          fixture: fixture
        )
      end

      expect(output).to eq(
        "#{LatexTesting::GREEN}PASS#{LatexTesting::RESET}\n" \
        "#{LatexTesting::RED}FAIL#{LatexTesting::RESET}\n" \
        "#{LatexTesting::YELLOW}SKIP#{LatexTesting::RESET}\n"
      )
    end
  end

  it "prints one result-count line per fixture in fixture output mode" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Fixture output")
      fixture.test("Passed test") {}
      fixture.test("Failed test") { raise("failure details") }
      fixture.manual_test("Skipped test")
      report = File.join(directory, "testresults.xml")

      output = capture_stdout do
        described_class.run(
          { output: :fixture, summary: false, failures: false, junit_report: report },
          fixture: fixture
        )
      end

      expect(output).to eq(
        "Fixture output: #{LatexTesting::GREEN}1 passed#{LatexTesting::RESET}, " \
        "#{LatexTesting::RED}1 failed#{LatexTesting::RESET}, " \
        "#{LatexTesting::YELLOW}1 skipped#{LatexTesting::RESET}\n"
      )
    end
  end

  it "keeps final failures and summary when quieting progress output" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Quiet output")
      fixture.test("Passed test") {}
      fixture.test("Failed test") { raise("failure details") }
      report = File.join(directory, "testresults.xml")

      output = capture_stdout do
        described_class.run(
          { output: :quiet, junit_report: report },
          fixture: fixture
        )
      end

      expect(output).not_to include("Passed test")
      expect(output).to include(
        "#{LatexTesting::RED}  Quiet output / Failed test: failure details#{LatexTesting::RESET}"
      )
      expect(output).to include(
        "#{LatexTesting::GREEN}1 test succeeded#{LatexTesting::RESET}, " \
        "#{LatexTesting::RED}1 test failed#{LatexTesting::RESET}, " \
        "#{LatexTesting::YELLOW}0 tests skipped#{LatexTesting::RESET}"
      )
    end
  end

  it "writes the default JUnit report in the current directory" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Default report")
      fixture.test("Passed test") {}

      Dir.chdir(directory) do
        output = capture_stdout do
          described_class.run(
            { output: :quiet, summary: false, failures: false },
            fixture: fixture
          )
        end

        expect(output).to be_empty
        expect(File).to exist(File.join(directory, "testresults.xml"))
      end
    end
  end

  it "rejects an unsupported output mode" do
    expect { described_class.run(output: :unknown) }
      .to raise_error(ArgumentError, "unsupported output mode: unknown")
  end

  it "reports only a selected test" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Fixture")
      selected_test = fixture.test("Selected") { log }
      fixture.test("Other") { log }
      report = File.join(directory, "testresults.xml")

      expect { described_class.run({ output: :verbose, junit_report: report }, test: selected_test) }
        .to output(/Selected.*PASS/m).to_stdout

      document = REXML::Document.new(File.read(report))
      test_cases = document.get_elements("testsuites/testsuite/testcase")
      expect(test_cases.map { |test_case| test_case.attributes["name"] }).to eq(["Selected"])
    end
  end

  it "marks every test in a fixture failed when the build fails" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(
        directory,
        "Build failure",
        build_callback: ->(*) { { success: false, pdf_filename: "fixture.pdf", log_filename: "fixture.log" } }
      )
      fixture.test("First") {}
      fixture.test("Second") {}

      expect { expect(fixture.execute).to be(false) }
        .to output(/First - .*FAIL.*Build did not pass.*Second - .*FAIL.*Build did not pass/m)
        .to_stdout
      expect(fixture.tests.map(&:result)).to eq(%i[failed failed])
    end
  end

  it "marks every test in a fixture failed when the build times out" do
    Dir.mktmpdir do |directory|
      callback = lambda do |_source, _temp_dir|
        sleep 10
        { success: true, pdf_filename: "fixture.pdf", log_filename: "fixture.log" }
      end
      fixture = create_fixture(directory, "Build timeout", build_callback: callback, build_timeout: 1)
      fixture.test("First") {}
      fixture.test("Second") {}

      expect { expect(fixture.execute).to be(false) }
        .to output(/First - .*FAIL.*timed out after 1 second.*Second - .*FAIL.*timed out after 1 second/m)
        .to_stdout
      expect(fixture.tests.map(&:result)).to eq(%i[failed failed])
    end
  end

  it "accepts build_timeout as a duration string via the Fixture DSL" do
    Dir.mktmpdir do |directory|
      callback = lambda do |_source, _temp_dir|
        sleep 10
        { success: true, pdf_filename: "fixture.pdf", log_filename: "fixture.log" }
      end
      fixture = create_fixture(directory, "DSL timeout", build_callback: callback)
      fixture.build_timeout("2s")
      fixture.test("First") {}

      expect { expect(fixture.execute).to be(false) }
        .to output(/timed out after 2 seconds/).to_stdout
      expect(fixture.tests.first.result).to eq(:failed)
    end
  end

  it "accepts build_timeout as an Integer via Runner.run options" do
    Dir.mktmpdir do |directory|
      callback = lambda do |_source, _temp_dir|
        sleep 10
        { success: true, pdf_filename: "fixture.pdf", log_filename: "fixture.log" }
      end
      fixture = create_fixture(directory, "Option timeout", build_callback: callback)
      fixture.test("First") {}

      described_class.run(
        { build_timeout: 1, output: :quiet, summary: false, failures: false },
        fixture: fixture
      )
      expect(fixture.tests.first.result).to eq(:failed)
      expect(fixture.tests.first.failure_message).to include("timed out after 1 second")
    end
  end

  it "uses the default build timeout when none is set" do
    Dir.mktmpdir do |directory|
      callback = lambda do |_source, temp_dir|
        File.write(File.join(temp_dir, "fixture.pdf"), "pdf")
        File.write(File.join(temp_dir, "fixture.log"), "log")
        { success: true, pdf_filename: "fixture.pdf", log_filename: "fixture.log" }
      end
      fixture = create_fixture(directory, "Default timeout", build_callback: callback)
      fixture.test("First") {}

      expect { expect(fixture.execute).to be(true) }
        .to output(/First - .*PASS/).to_stdout
    end
  end

  it "rejects invalid build_timeout in Runner.run options" do
    expect do
      described_class.run(build_timeout: "not-a-duration")
    end.to raise_error(ArgumentError, /Invalid duration string/)
  end

  it "runs named log tests after an expected compilation failure" do
    Dir.mktmpdir do |directory|
      callback = lambda do |_source, temp_dir|
        File.write(File.join(temp_dir, "fixture.log"), "expected diagnostic")
        { success: false, pdf_filename: "fixture.pdf", log_filename: "fixture.log" }
      end
      fixture = create_fixture(directory, "Expected failure", build_callback: callback)
      fixture.expect_compilation_failure
      fixture.requires_log("expected diagnostic")

      expect { expect(fixture.execute).to be(true) }
        .to output(/Log contains 'expected diagnostic'.*PASS/m).to_stdout
      expect(fixture.tests.first.result).to eq(:passed)
    end
  end

  it "fails all fixture tests when compilation succeeds unexpectedly" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Unexpected success")
      fixture.expect_compilation_failure
      fixture.test("First") {}
      fixture.test("Second") {}

      expect { expect(fixture.execute).to be(false) }
        .to output(/First - .*FAIL.*Build passed unexpectedly.*Second - .*FAIL.*Build passed unexpectedly/m)
        .to_stdout
      expect(fixture.tests.map(&:result)).to eq(%i[failed failed])
    end
  end

  it "does not reuse a previous PDF after an expected failed build" do
    Dir.mktmpdir do |directory|
      build_succeeded = true
      callback = lambda do |_source, temp_dir|
        File.write(File.join(temp_dir, "fixture.pdf"), "pdf") if build_succeeded
        File.write(File.join(temp_dir, "fixture.log"), "expected failure") unless build_succeeded
        { success: build_succeeded, pdf_filename: "fixture.pdf", log_filename: "fixture.log" }
      end
      fixture = create_fixture(directory, "Stale PDF", build_callback: callback)
      fixture.manual_test("The output PDF exists")
      legacy_output_dir = File.join(directory, "Stale PDF")
      FileUtils.mkdir_p(legacy_output_dir)
      File.write(File.join(legacy_output_dir, "fixture.pdf"), "old pdf")
      File.write(File.join(legacy_output_dir, "fixture.log"), "old log")

      expect { expect(fixture.execute).to be(true) }
        .to output(/MANUAL TEST SKIPPED/).to_stdout
      expect(File.file?(File.join(directory, "Stale PDF.pdf"))).to be(true)
      expect(File.file?(File.join(legacy_output_dir, "fixture.pdf"))).to be(false)
      expect(File.file?(File.join(legacy_output_dir, "fixture.log"))).to be(false)

      fixture.expect_compilation_failure
      build_succeeded = false

      expect { expect(fixture.execute).to be(false) }
        .to output(/No PDF file produced by LaTeX build/).to_stdout
      expect(File.file?(File.join(directory, "Stale PDF.pdf"))).to be(false)
      expect(File.read(File.join(directory, "Stale PDF.log"))).to eq("expected failure")
    end
  end

  it "sanitizes fixture names used in file paths" do
    Dir.mktmpdir do |directory|
      callback = lambda do |_source, temp_dir|
        File.write(File.join(temp_dir, "fixture.pdf"), "pdf")
        File.write(File.join(temp_dir, "fixture.log"), "log")
        { success: true, pdf_filename: "fixture.pdf", log_filename: "fixture.log" }
      end
      fixture = create_fixture(directory, "Integration: Multiple Child Types", build_callback: callback)
      fixture.test("A test") {}

      expect { expect(fixture.execute).to be(true) }
        .to output(/A test.*PASS/m).to_stdout
      expect(File).to exist(File.join(directory, "Integration_ Multiple Child Types.pdf"))
    end
  end

  it "writes the named PDF beside the fixture output directory" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Named output")
      fixture.test("The PDF path uses the fixture name") do
        expect(File.basename(pdf_path)).to eq("Named output.pdf")
      end

      expect { expect(fixture.execute).to be(true) }
        .to output(/The PDF path uses the fixture name.*PASS/m).to_stdout
      expect(File.file?(File.join(directory, "Named output.pdf"))).to be(true)
      expect(File.directory?(File.join(directory, "Named output"))).to be(false)
    end
  end

  it "shares the cached log and PDF execution across named tests" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Cache check")
      fixture.test("First") do
        log
        generated_pdf.pages.count
      end
      fixture.test("Second") do
        log
        generated_pdf.pages.count
      end

      document_class = Class.new
      document_class.define_singleton_method(:open) { |_path| Struct.new(:pages).new([]) }
      hexa_pdf = Module.new
      hexa_pdf.const_set(:Document, document_class)
      stub_const("HexaPDF", hexa_pdf)
      allow_any_instance_of(LatexTesting::Assertion::Execution)
        .to receive(:require).with("hexapdf")
      expect(document_class).to receive(:open).once.and_call_original
      expect(fixture.instance_variable_get(:@build_callback)).to receive(:call).once.and_call_original
      expect(File).to receive(:read)
        .with(a_string_matching(/fixture\.log\z/)).once.and_call_original

      expect { expect(fixture.execute).to be(true) }
        .to output(/First - .*PASS.*Second - .*PASS/m).to_stdout
    end
  end

  it "runs manual tests interactively and fails when the user rejects one" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Manual")
      fixture.manual_test("The title is visible")
      allow($stdin).to receive(:gets).and_return("no\n")

      expect do
        expect(fixture.execute(user_interaction: true)).to be(false)
      end.to output(
        /The title is visible - PDF: .*Manual\.pdf.*Does this test pass\?.*FAIL.*Manual test rejected/m
      ).to_stdout
    end
  end

  it "passes build_timeout through to the fixture builder" do
    Dir.mktmpdir do |directory|
      callback = lambda do |_source, _temp_dir|
        sleep 10
        { success: true, pdf_filename: "fixture.pdf", log_filename: "fixture.log" }
      end
      fixture = create_fixture(directory, "Builder timeout", build_callback: callback)
      fixture.test("First") {}

      expect { fixture.execute(build_timeout: 1) }.to output(/timed out after 1 second/).to_stdout
      expect(fixture.tests.first.result).to eq(:failed)
    end
  end

  it "fails all tests with the build error message when the build errors" do
    Dir.mktmpdir do |directory|
      fixture = LatexTesting::Fixture.new(
        "Build error",
        output_dir: File.join(directory, "Build error"),
        input_dir: directory,
        definition_file: File.join(directory, "tests.rb")
      )
      fixture.test("First") {}
      fixture.test("Second") {}

      expect { expect(fixture.execute).to be(false) }
        .to output(/First - .*FAIL.*no \.tex file given.*Second - .*FAIL.*no \.tex file given/m)
        .to_stdout
      expect(fixture.tests.map(&:result)).to eq(%i[failed failed])
    end
  end

  it "prints the fixture summary with passed, failed, and skipped counts" do
    Dir.mktmpdir do |directory|
      fixture = create_fixture(directory, "Summary fixture")
      fixture.test("Passing") {}
      fixture.test("Failing") { raise "boom" }
      fixture.manual_test("Skipped")

      output = capture_stdout { fixture.execute(output: :fixture) }
      expect(output).to eq(
        "Summary fixture: #{LatexTesting::GREEN}1 passed#{LatexTesting::RESET}, " \
        "#{LatexTesting::RED}1 failed#{LatexTesting::RESET}, " \
        "#{LatexTesting::YELLOW}1 skipped#{LatexTesting::RESET}\n"
      )
    end
  end

  def create_fixture(directory, name, build_callback: default_build_callback, build_timeout: nil)
    File.write(File.join(directory, "fixture.tex"), "")
    fixture = LatexTesting::Fixture.new(
      name,
      output_dir: File.join(directory, name),
      input_dir: directory,
      definition_file: File.join(directory, "tests.rb"),
      build_callback: build_callback,
      build_timeout: build_timeout
    )
    fixture.file("fixture.tex")
    fixture
  end

  def default_build_callback
    lambda do |_source, temp_dir|
      File.write(File.join(temp_dir, "fixture.pdf"), "pdf")
      File.write(File.join(temp_dir, "fixture.log"), "log")
      { success: true, pdf_filename: "fixture.pdf", log_filename: "fixture.log" }
    end
  end

  def capture_stdout
    output = StringIO.new
    original_stdout = $stdout
    $stdout = output
    yield
    output.string
  ensure
    $stdout = original_stdout
  end
end

RSpec.describe LatexTesting::Test do
  it "marks a skipped manual test as a passing result and requires a PDF" do
    Dir.mktmpdir do |directory|
      File.write(File.join(directory, "fixture.tex"), "")
      fixture = LatexTesting::Fixture.new(
        "Manual",
        output_dir: File.join(directory, "Manual"),
        input_dir: directory,
        definition_file: File.join(directory, "tests.rb"),
        build_callback: lambda do |_source, temp_dir|
          File.write(File.join(temp_dir, "fixture.pdf"), "pdf")
          File.write(File.join(temp_dir, "fixture.log"), "log")
          { success: true, pdf_filename: "fixture.pdf", log_filename: "fixture.log" }
        end
      )
      fixture.file("fixture.tex")
      test = fixture.manual_test("The title is visible")

      expect { expect(fixture.execute).to be(true) }
        .to output(/The title is visible.*MANUAL TEST SKIPPED/m).to_stdout
      expect(test.result).to eq(:manual_test_skipped)
    end
  end
end
