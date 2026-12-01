# frozen_string_literal: true

require "fileutils"
require "open3"
require "socket"
require "tmpdir"

# A throwaway Rails app, run in its own processes (bin/rails), so Rails never
# leaks into the rest of the suite.
module RailsAppFixture
  REPO_ROOT = File.expand_path("../..", __dir__)
  ENV_VARS = {"RAILS_ENV" => "development", "BUNDLE_GEMFILE" => "#{REPO_ROOT}/Gemfile"}.freeze

  APP_FILES = {
    "config/boot.rb" => <<~RUBY,
      ENV["BUNDLE_GEMFILE"] ||= "#{REPO_ROOT}/Gemfile"
      require "bundler/setup"
    RUBY
    "config/application.rb" => <<~RUBY,
      require_relative "boot"
      require "rails"
      require "active_record/railtie"
      require "action_controller/railtie"
      require "action_mailer/railtie"
      require "i18n/active_record"
      require "autochthon"

      module Dummy
        class Application < Rails::Application
          config.load_defaults 8.1
          config.eager_load = false
          config.logger = Logger.new(nil)
          config.secret_key_base = "x" * 64
        end
      end
    RUBY
    "config/environment.rb" => <<~RUBY,
      require_relative "application"
      Rails.application.initialize!
    RUBY
    "config/database.yml" => <<~YAML,
      development:
        adapter: sqlite3
        database: db/development.sqlite3
      production:
        adapter: sqlite3
        database: db/production.sqlite3
    YAML
    "config/routes.rb" => <<~RUBY,
      Rails.application.routes.draw do
      end
    RUBY
    "config/locales/en.yml" => <<~YAML,
      en:
        greeting: "Hello from YAML"
    YAML
    "Rakefile" => <<~RUBY,
      require_relative "config/application"
      Rails.application.load_tasks
    RUBY
    "bin/rails" => <<~RUBY
      APP_PATH = File.expand_path("../config/application", __dir__)
      require_relative "../config/boot"
      require "rails/commands"
    RUBY
  }.freeze

  # Writes the app into a new temporary directory and returns its path.
  # `files` adds files or replaces the default ones.
  def self.build(files = {})
    root = Dir.mktmpdir("autochthon-rails-app")
    APP_FILES.merge(files).each do |path, content|
      FileUtils.mkdir_p(File.join(root, File.dirname(path)))
      File.write(File.join(root, path), content)
    end
    root
  end

  # Runs bin/rails in the app, in development, and returns its output.
  def self.rails(root, *args)
    out, status = Bundler.with_unbundled_env do
      Open3.capture2e(ENV_VARS, RbConfig.ruby, "bin/rails", *args, chdir: root)
    end
    raise "bin/rails #{args.join(' ')} failed:\n#{out}" unless status.success?

    out
  end

  # Starts `bin/rails server` in the environment (development by default) on
  # a free local port and waits until it accepts connections. Returns
  # [pid, base_url, log_path].
  def self.serve(root, timeout: 60, env: "development")
    port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }
    log = File.join(root, "log/server.log")
    FileUtils.mkdir_p(File.dirname(log))
    pid = Bundler.with_unbundled_env do
      Process.spawn(ENV_VARS.merge("RAILS_ENV" => env), RbConfig.ruby, "bin/rails", "server", "-b", "127.0.0.1", "-p", port.to_s,
                    chdir: root, out: log, err: log)
    end

    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    begin
      TCPSocket.new("127.0.0.1", port).close
    rescue Errno::ECONNREFUSED
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline || Process.waitpid(pid, Process::WNOHANG)
        stop(pid)
        raise "bin/rails server did not start:\n#{File.read(log)}"
      end
      sleep 0.2
      retry
    end

    [pid, "http://127.0.0.1:#{port}", log]
  end

  def self.stop(pid)
    Process.kill("TERM", pid)
    Process.wait(pid)
  rescue Errno::ESRCH, Errno::ECHILD
    nil
  end
end
