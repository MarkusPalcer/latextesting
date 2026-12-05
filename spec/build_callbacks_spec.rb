# frozen_string_literal: true

# rubocop:disable Metrics/BlockLength
RSpec.describe LatexTesting::BuildCallbacks do
  describe ".latexmk" do
    it "runs latexmk for the source and reports its artifact filenames" do
      Dir.mktmpdir do |directory|
        source = File.join(directory, "chapter.tex")
        output_dir = File.join(directory, "build")
        FileUtils.mkdir_p(output_dir)
        File.write(source, "")
        status = instance_double(Process::Status, success?: true)

        expect(Dir).to receive(:chdir).with(directory).and_yield
        expect(Process).to receive(:spawn).with(
          "latexmk",
          "-pdf",
          "-interaction=nonstopmode",
          "-shell-escape",
          "-synctex=0",
          "-outdir=#{output_dir}",
          "-jobname=chapter",
          source,
          out: File::NULL,
          err: File::NULL
        ).and_return(123)
        expect(Process).to receive(:wait2).with(123).and_return([123, status])

        expect(described_class.latexmk(source, output_dir)).to eq(
          success: true,
          pdf_filename: "chapter.pdf",
          log_filename: "chapter.log"
        )
      end
      # rubocop:enable Metrics/BlockLength
    end

    it "reports a missing latexmk executable explicitly" do
      allow(Dir).to receive(:chdir).and_yield
      allow(Process).to receive(:spawn).and_raise(Errno::ENOENT)

      expect { described_class.latexmk("/tmp/source.tex", "/tmp/output") }
        .to raise_error(RuntimeError, /latexmk executable not found/)
    end
  end
end
