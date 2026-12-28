#!/usr/bin/env ruby
# frozen_string_literal: true

require 'optparse'
require 'open3'
require 'pathname'

SYSTEMS = %w[
  morphenator-core
  basic-morphenator
  demo-morphenator
  basic-editor-morph
].freeze

LISP_EVAL_SCRIPT = <<~LISP.freeze
  (require :asdf)
  (defun ensure-trailing-slash (s)
    (if (and (plusp (length s))
             (char= (char s (1- (length s))) #\\/))
        s
        (concatenate 'string s "/")))
  (let* ((sd (uiop:getenv "MORPH_SYS_DIR"))
         (rd (uiop:getenv "MORPH_ROOT_DIR"))
         (sys (uiop:getenv "MORPH_SYS"))
         (tsys (uiop:getenv "MORPH_TEST_SYS"))
         (forcep (string= "t" (uiop:getenv "MORPH_FORCE"))))
    (push (uiop:parse-native-namestring (ensure-trailing-slash sd)) asdf:*central-registry*)
    (push (uiop:parse-native-namestring (ensure-trailing-slash rd)) asdf:*central-registry*)
    (handler-case
        (progn
          (asdf:load-system tsys)
          (asdf:test-system sys :force forcep))
      (error (e)
        (format *error-output* "~&TEST ERROR in ~A: ~A~%" tsys e)
        (uiop:quit 1))))
  (uiop:quit 0)
LISP

options = {
  only: nil,
  fail_fast: false,
  force: true,
  list_only: false
}

parser = OptionParser.new do |opts|
  opts.banner = 'Usage: ./run-all-tests.rb [options]'

  opts.on('--only SYSTEM', 'Run only one system (morphenator-core, basic-morphenator, demo-morphenator, or basic-editor-morph)') do |sys|
    options[:only] = sys
  end

  opts.on('--fail-fast', 'Stop at the first failing test suite') do
    options[:fail_fast] = true
  end

  opts.on('--no-force', 'Allow ASDF to skip test-op if already satisfied') do
    options[:force] = false
  end

  opts.on('--list', 'Print the test systems and exit') do
    options[:list_only] = true
  end

  opts.on('-h', '--help', 'Show this help') do
    puts opts
    exit 0
  end
end

begin
  parser.parse!(ARGV)
rescue OptionParser::InvalidOption, OptionParser::MissingArgument => e
  warn e.message
  warn parser
  exit 2
end

systems =
  if options[:only]
    unless SYSTEMS.include?(options[:only])
      warn "Unknown system: #{options[:only]}"
      exit 2
    end
    [options[:only]]
  else
    SYSTEMS
  end

if options[:list_only]
  systems.each { |sys| puts "#{sys}/tests" }
  exit 0
end

root_dir = Pathname.new(__FILE__).realpath.dirname
lisp_bin = ENV.fetch('LISP_BIN', 'sbcl')

def run_one_system(lisp_bin, root_dir, sys, force:)
  sys_dir = root_dir.join(sys)
  test_sys = "#{sys}/tests"

  puts "\n=== Testing #{test_sys} (#{sys_dir}) ==="

  env = {
    'MORPH_SYS' => sys,
    'MORPH_TEST_SYS' => test_sys,
    'MORPH_SYS_DIR' => sys_dir.to_s,
    'MORPH_ROOT_DIR' => root_dir.to_s,
    'MORPH_FORCE' => force ? 't' : 'nil'
  }

  cmd = [
    lisp_bin,
    '--noinform',
    '--non-interactive',
    '--eval', LISP_EVAL_SCRIPT.tr("\n", ' ')
  ]

  # Stream output live while keeping exit status accurate.
  status = nil
  Open3.popen2e(env, *cmd) do |stdin, io, wait_thr|
    stdin.close
    io.each_line do |line|
      print line
    end
    status = wait_thr.value
  end

  status.success?
end

passed = 0
failed_systems = []

systems.each do |sys|
  if run_one_system(lisp_bin, root_dir, sys, force: options[:force])
    passed += 1
  else
    failed_systems << "#{sys}/tests"
    warn "FAIL: #{sys}/tests"
    break if options[:fail_fast]
  end
end

puts "\nSummary: #{passed} passed, #{failed_systems.size} failed"
unless failed_systems.empty?
  warn "Failed suites: #{failed_systems.join(' ')}"
  exit 1
end
