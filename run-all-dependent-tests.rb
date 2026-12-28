#!/usr/bin/env ruby
# frozen_string_literal: true

require 'optparse'
require 'open3'
require 'pathname'
# install dependencies
# sudo apt install ruby-dev
# gem install debug
require 'debug'
# debugger
# 1==1

systems = {
  'morphenator-core': 'all-tests-loader.sh',
  'basic-morphenator': 'all-tests-loader.sh',
  'demo-morphenator': 'all-tests-loader.sh',
  'basic-editor-morph': 'run-tests.sh'
}

script_path = File.expand_path(__FILE__)
lisp_folder = File.dirname(File.dirname(script_path))

reviewed = {}
systems.each do |folder, script|
  new_dirpath = "#{lisp_folder}/#{folder}/tests"
  Dir.chdir new_dirpath

  output = `#{new_dirpath}/#{script}`
  ols = output.lines.select{ |line| ['Did', 'Pass', 'Skip', 'Fail'].collect{ |s| line.index(s) }.any? }
  reviewed[folder] = ols
end

puts "========================================"
reviewed.each do |folder, outcomes|
  puts folder
  puts outcomes
end
