# frozen_string_literal: true

module LatexTesting
  # Compiler callbacks provided by the framework.
  module BuildCallbacks
    module_function

    def latexmk(source, output_dir)
      basename = Pathname(source).basename.sub_ext("").to_s
      {
        success: compile_with_latexmk(source, output_dir, basename),
        pdf_filename: "#{basename}.pdf",
        log_filename: "#{basename}.log"
      }
    rescue Errno::ENOENT => e
      raise "latexmk executable not found: #{e.message}"
    end

    def compile_with_latexmk(source, output_dir, basename)
      pid = Dir.chdir(File.dirname(source)) do
        Process.spawn(*latexmk_command(source, output_dir, basename), **compiler_output_options)
      end
      Process.wait2(pid).last.success?
    end

    def latexmk_command(source, output_dir, basename)
      [
        "latexmk",
        "-pdf",
        "-interaction=nonstopmode",
        "-shell-escape",
        "-synctex=0",
        "-outdir=#{output_dir}",
        "-jobname=#{basename}",
        source
      ]
    end

    def compiler_output_options
      return { out: $stdout, err: $stderr } if ENV.key?("RAKE_VERBOSE")

      { out: File::NULL, err: File::NULL }
    end
  end
end
