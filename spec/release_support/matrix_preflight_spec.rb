# spec/release_support/matrix_preflight_spec.rb
# frozen_string_literal: true

require 'spec_helper'

require 'open3'
require 'tempfile'

# The entry points are shell commands rather than Ruby classes.
# rubocop:disable-next RSpec/DescribeClass
RSpec.describe 'local Ruby matrix preflight' do
  let(:root) { File.expand_path('../..', __dir__) }

  def run_matrix(command, strict:)
    Tempfile.create('printavo-mise') do |mise|
      mise.write(<<~SH)
        #!/usr/bin/env sh
        [ "$2" != "ruby@4.1.0" ]
      SH
      mise_path = mise.path
      File.chmod(0o700, mise_path)
      mise.close
      env = { 'MISE_BIN' => mise_path, 'PRINTAVO_REQUIRE_FULL_RUBY_MATRIX' => strict ? '1' : nil }

      Open3.capture3(env, File.join(root, 'bin', command))
    end
  end

  %w[spec lint].each do |command|
    it "fails strict #{command} when a Ruby lane is unavailable" do
      output, error, result = run_matrix(command, strict: true)

      expect(result).not_to be_success
      expect(error).to include('release validation requires Ruby 4.1.0')
      expect(output.scan(/^  Ruby ([\d.]+) +✓ pass$/).flatten).to eq(%w[4.0.2 3.4.11 3.3.11])
    end

    it "allows a development #{command} run to skip an unavailable Ruby" do
      output, _error, result = run_matrix(command, strict: false)

      expect(result).to be_success
      expect(output).to include('ruby 4.1.0 not installed')
      expect(output.scan(/^  Ruby ([\d.]+) +✓ pass$/).flatten).to eq(%w[4.0.2 3.4.11 3.3.11])
    end
  end
end
