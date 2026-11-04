# frozen_string_literal: true

require 'bundler/setup'
require 'bundler/gem_tasks'

require 'rspec/core/rake_task'
RSpec::Core::RakeTask.new(:spec)

require 'yard'
namespace :docs do
  # yard-markdown also emits every project-level .md (docs/, CLAUDE.md, ...)
  # as an "extra file"; only the class reference belongs under /api/.
  YARD::Rake::YardocTask.new(:api) do |t|
    t.after = lambda do
      keep = %w[Poly Poly.md]
      Dir.children('docs/api').each do |name|
        FileUtils.rm_rf(File.join('docs/api', name)) unless keep.include?(name)
      end
    end
  end
end

task default: :spec
