#!/usr/bin/env ruby
# frozen_string_literal: true

require "open3"

# Check if we are in the right directory
unless File.basename(Dir.pwd) == "morphenator-core"
  warn "Error: This script must be run from inside the 'morphenator-core' directory."
  warn "Current directory: #{Dir.pwd}"
  exit 1
end

repos = [
  { name: "morphenator-core",   dir: ".",                          script: nil,                 runner: "tests/all-tests-loader.sh" },
  { name: "basic-morphenator",  dir: "../basic-morphenator",       script: "all-tests-loader.sh", runner: "tests/all-tests-loader.sh" },
  { name: "demo-morphenator",   dir: "../demo-morphenator",        script: "all-tests-loader.sh", runner: "tests/all-tests-loader.sh" },
  { name: "basic-editor-morph", dir: "../basic-editor-morph",      script: "run-tests.sh",        runner: "tests/run-tests.sh" }
]

def run_runner(repo_dir, runner_rel_path)
  runner_path = File.expand_path(runner_rel_path, repo_dir)
  unless File.exist?(runner_path)
    return ["Runner not found: #{runner_path}\n", false]
  end

  runner_dir = File.dirname(runner_path)
  runner_file = File.basename(runner_path)
  cmd = File.executable?(runner_path) ? ["./#{runner_file}"] : ["bash", runner_file]

  output, status = Open3.capture2e(*cmd, chdir: runner_dir)
  [output, status.success?]
end

summaries = []
failures = []

repos.each do |repo|
  repo_dir = File.expand_path(repo[:dir])
  puts "=========================================="
  puts "Processing #{repo[:name]} in #{repo_dir}"
  puts "=========================================="

  unless Dir.exist?(repo_dir)
    msg = "Directory not found: #{repo_dir}"
    warn msg
    failures << "#{repo[:name]} (#{msg})"
    next
  end

  combined_output = +""
  all_ok = true

  if repo[:script]
    script_path = File.join(repo_dir, repo[:script])
    if File.exist?(script_path)
      puts "Running #{repo[:script]}..."
      out, ok = Open3.capture2e("bash", repo[:script], chdir: repo_dir)
      puts out
      combined_output << out
      all_ok &&= ok
    else
      puts "No #{repo[:script]} found, running #{repo[:runner]} directly..."
      out, ok = run_runner(repo_dir, repo[:runner])
      puts out
      combined_output << out
      all_ok &&= ok
    end
  else
    puts "Running #{repo[:runner]}..."
    out, ok = run_runner(repo_dir, repo[:runner])
    puts out
    combined_output << out
    all_ok &&= ok
  end

  summary_lines = combined_output.lines.grep(/Did|Pass|Skip|Fail/)
  summaries << [repo[:name], summary_lines, all_ok]
  failures << "#{repo[:name]} (exit status != 0)" unless all_ok
  puts
end

puts "============ aggregated tests ============================"
puts
summaries.each do |name, lines, ok|
  status_tag = ok ? "OK" : "FAIL"
  puts "#{name} [#{status_tag}]"
  if lines.empty?
    puts "  (no summary lines captured)"
  else
    lines.each_with_index do |line, idx|
      label = name == "demo-morphenator" && lines.size > 1 ? (idx.zero? ? "[headless] " : "[gtk4] ") : ""
      puts "  #{label}#{line.rstrip}"
    end
  end
  puts
end

unless failures.empty?
  warn "Failures detected in: #{failures.join(', ')}"
  exit 1
end
