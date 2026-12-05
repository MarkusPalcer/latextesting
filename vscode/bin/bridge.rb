# frozen_string_literal: true

require "json"
require "latextesting"

begin
  request = JSON.parse($stdin.read)
  response = LatexTesting::VSCodeBridge.handle(request)
  $stdout.write(JSON.generate(response))
  $stdout.write("\n")
rescue StandardError => e
  $stdout.write(JSON.generate("error" => { "message" => e.message }))
  $stdout.write("\n")
  exit 1
end
