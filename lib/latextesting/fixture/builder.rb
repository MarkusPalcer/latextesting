# frozen_string_literal: true

require "timeout"

module LatexTesting
  class Fixture
    # Handles the compile and artifact lifecycle for a fixture.
    class Builder
      attr_reader :log_path

      def initialize(**configuration)
        @name = configuration.fetch(:name)
        @file = configuration.fetch(:file)
        @input_dir = configuration.fetch(:input_dir)
        @output_dir = configuration.fetch(:output_dir)
        @output_pdf_path = configuration.fetch(:output_pdf_path)
        @output_log_path = File.join(File.dirname(@output_pdf_path), "#{LatexTesting.sanitize_filename(@name)}.log")
        @expect_compilation_failure = configuration.fetch(:expect_compilation_failure)
        @build = configuration.fetch(:build)
        @build_timeout = configuration.fetch(:build_timeout, Duration::DEFAULT_BUILD_TIMEOUT)
      end

      def build(temp_dir)
        source = source_path
        remove_previous_artifacts
        @build_started = true
        execute_build(source, temp_dir)
        nil
      rescue StandardError => e
        report_build_error(e, temp_dir)
      end

      private

      def execute_build(source, temp_dir)
        build_result = if @build_timeout
                         Timeout.timeout(@build_timeout) do
                           normalize_build_result(@build.call(source, temp_dir), temp_dir)
                         end
                       else
                         normalize_build_result(@build.call(source, temp_dir), temp_dir)
                       end
        @log_path = build_result.fetch(:log_path)
        validate_build_result(build_result.fetch(:success))
        persist_build(build_result)
      rescue Timeout::Error
        raise "Build timed out after #{@build_timeout} seconds"
      end

      def report_build_error(error, temp_dir)
        save_failure_log(@log_path || temp_file(temp_dir, ".log")) if @build_started
        "#{@file || @name}: #{error.message}"
      end

      def remove_previous_artifacts
        FileUtils.rm_f(File.join(@output_dir, "fixture.pdf"))
        FileUtils.rm_f(File.join(@output_dir, "fixture.log"))
        FileUtils.rm_f(@output_pdf_path)
        FileUtils.rm_f(@output_log_path)
      end

      def source_path
        raise "no .tex file given" unless @file

        source = Pathname.new(@input_dir).join(@file).expand_path.to_s
        raise "#{@file} not found" unless File.file?(source)

        FileUtils.mkdir_p(File.dirname(@output_dir))
        source
      end

      def normalize_build_result(result, temp_dir)
        validate_build_result_shape(result)

        {
          success: result[:success],
          pdf_path: artifact_path(result[:pdf_filename], temp_dir, :pdf_filename),
          log_path: artifact_path(result[:log_filename], temp_dir, :log_filename)
        }
      end

      def validate_build_result_shape(result)
        required_keys = %i[success pdf_filename log_filename]
        unless result.is_a?(Hash) && (required_keys - result.keys).empty?
          raise ArgumentError, "build callback must return a Hash with :success, :pdf_filename, and :log_filename"
        end
        raise ArgumentError, "build callback success must be Boolean" unless [true, false].include?(result[:success])
      end

      def artifact_path(filename, temp_dir, key)
        validate_artifact_filename(filename, key)
        root = Pathname(File.expand_path(temp_dir))
        path = Pathname(File.expand_path(filename, root))
        validate_artifact_location(path, root, key)
        path.to_s
      end

      def validate_artifact_filename(filename, key)
        return if filename.is_a?(String) && !filename.empty? && !Pathname(filename).absolute?

        raise ArgumentError, "build callback #{key} must be a non-empty relative filename"
      end

      def validate_artifact_location(path, root, key)
        relative = path.relative_path_from(root)
        return unless relative.to_s == "." || relative.each_filename.first == ".."

        raise ArgumentError, "build callback #{key} must stay inside the temporary output directory"
      end

      def validate_build_result(build_succeeded)
        return unless build_succeeded == @expect_compilation_failure

        message = build_succeeded ? "Build passed unexpectedly" : "Build did not pass"
        raise message
      end

      def persist_build(build_result)
        if build_result.fetch(:success)
          pdf_path = build_result.fetch(:pdf_path)
          raise "Build completed without producing a PDF" unless File.file?(pdf_path)

          FileUtils.cp(pdf_path, @output_pdf_path)
        else
          save_failure_log(build_result.fetch(:log_path))
        end
      end

      def save_failure_log(temp_log)
        log = if File.file?(temp_log)
                File.read(temp_log)
              else
                "Build failed for #{@file}"
              end
        File.write(@output_log_path, log)
      end

      def temp_file(temp_dir, extension)
        File.join(temp_dir, Pathname.new(@file).basename.sub_ext(extension))
      end
    end
  end
end
