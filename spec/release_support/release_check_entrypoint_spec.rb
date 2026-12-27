# spec/release_support/release_check_entrypoint_spec.rb
# frozen_string_literal: true

require 'spec_helper'

require 'fileutils'
require 'open3'
require 'rbconfig'
require 'tmpdir'

# The entry point is a shell command rather than a Ruby class.
# rubocop:disable-next RSpec/DescribeClass
RSpec.describe 'release-check entry point' do
  let(:root) { File.expand_path('../..', __dir__) }

  def copy_entry_points(dir)
    %w[
      .mise.toml bin/_lib.sh bin/release-check bin/spec bin/lint
      bin/support/release_command.rb bin/support/release_guard.rb lib/printavo/version.rb
    ].each do |path|
      target = File.join(dir, path)
      FileUtils.mkdir_p(File.dirname(target))
      FileUtils.cp(File.join(root, path), target, preserve: true)
    end
    write_command(File.join(dir, 'bin/package'), "echo 'fixture package ran'\n")
  end

  def write_command(path, script)
    File.write(path, "#!/bin/sh\n#{script}")
    File.chmod(0o700, path)
  end

  def stub_git(dir)
    write_command(File.join(dir, 'git'), <<~SH)
      case "$1" in
        branch) echo master ;;
        status) exit 0 ;;
        rev-parse) echo fixture-head ;;
        rev-list) exit 1 ;;
        ls-remote)
          if [ "$3" = refs/heads/master ]; then echo 'fixture-head refs/heads/master'; fi ;;
        *) exit 64 ;;
      esac
    SH
  end

  def stub_mise(dir)
    write_command(File.join(dir, 'mise'), <<~SH)
      case "$2" in
        --) shift 3; exec "$PRINTAVO_FIXTURE_RUBY" "$@" ;;
        ruby@4.1.0) exit 1 ;;
        ruby@*) exit 0 ;;
        *) exit 64 ;;
      esac
    SH
  end

  def run_release_check
    Dir.mktmpdir('printavo-release-check') do |dir|
      copy_entry_points(dir)
      stub_git(dir)
      stub_mise(dir)
      env = {
        'MISE_BIN' => File.join(dir, 'mise'),
        'PATH' => "#{dir}#{File::PATH_SEPARATOR}#{ENV.fetch('PATH')}",
        'PRINTAVO_FIXTURE_RUBY' => RbConfig.ruby,
        'PRINTAVO_REQUIRE_FULL_RUBY_MATRIX' => nil
      }

      Open3.capture3(env, File.join(dir, 'bin/release-check'))
    end
  end

  it 'rejects a missing interpreter before reaching package verification' do
    output, error, status = run_release_check

    expect(status).not_to be_success
    expect(error).to include('release validation requires Ruby 4.1.0', 'spec failed')
    expect(output).not_to include('fixture package ran', 'Dry run passed')
  end
end
