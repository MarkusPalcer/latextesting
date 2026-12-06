# frozen_string_literal: true

module LatexTesting
  class Assertion
    class Execution
      # Combines assertion helpers with a HexaPDF document's public API.
      class PDFExecution
        def initialize(execution, document)
          @execution = execution
          @document = document
        end

        def pages
          pdf_path = @execution.pdf_path if @execution.respond_to?(:pdf_path)
          @pages ||= PageCollection.new(@document.pages, pdf_path: pdf_path)
        end

        def method_missing(name, *arguments, **keywords, &block)
          target = @execution.respond_to?(name) ? @execution : @document
          target.public_send(name, *arguments, **keywords, &block)
        end

        def respond_to_missing?(name, include_private)
          @execution.respond_to?(name, include_private) || @document.respond_to?(name, include_private)
        end
      end
    end
  end
end
