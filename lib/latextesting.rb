# frozen_string_literal: true

require_relative "latextesting/version"

require "fileutils"
require "pathname"
require "timeout"
require "tmpdir"

require_relative "latextesting/error"
require_relative "latextesting/boundary"
require_relative "latextesting/duration"
require_relative "latextesting/assertion/boundary_matchers"
require_relative "latextesting/assertion/execution"
require_relative "latextesting/target_unit"
require_relative "latextesting/assertion/pdf_frame"
require_relative "latextesting/assertion/pdf_frame_collection"
require_relative "latextesting/assertion/pdf_page"
require_relative "latextesting/assertion/pdf_page_collection"
require_relative "latextesting/assertion/pdf_execution"
require_relative "latextesting/build_callbacks"
require_relative "latextesting/fixture"
require_relative "latextesting/test"
require_relative "latextesting/definition_context"
require_relative "latextesting/fixture/builder"
require_relative "latextesting/junit_report"
require_relative "latextesting/runner"
require_relative "latextesting/vscode_bridge"

module LatexTesting
  GREEN = "\e[32m"
  YELLOW = "\e[33m"
  RED = "\e[31m"
  RESET = "\e[0m"

  PROJECT_ROOT = Pathname(Dir.pwd).realpath.freeze
  OUT_DIR = PROJECT_ROOT.join("out").freeze

  # Characters invalid in filenames on Windows or Linux.
  INVALID_FILENAME_CHARS = %r![<>:"/\\|?*\x00]!.freeze

  # Replaces characters invalid in filenames on Windows or Linux with underscores,
  # so fixture names can safely be used as directory and file names.
  def self.sanitize_filename(name)
    name.to_s.gsub(INVALID_FILENAME_CHARS, "_")
  end
end
