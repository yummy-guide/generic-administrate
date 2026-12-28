require "bundler/gem_tasks"

namespace :browser do
  desc "ブラウザで動かすテスト用の HTML を tmp/browser_fixtures に出力する"
  task :fixtures do
    ruby "spec/browser/render_fixtures.rb"
  end
end

begin
  require "rspec/core/rake_task"

  RSpec::Core::RakeTask.new(:spec)
  task default: :spec
rescue LoadError
  task default: :test
end

