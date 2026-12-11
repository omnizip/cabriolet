#!/usr/bin/env ruby
# frozen_string_literal: true

# Smoke test for an installed cabriolet gem — runs AFTER `gem install`,
# never against the source tree. The native engine is a hard
# requirement on the platform gems: the whole product is the Rust
# read path.

require "fileutils"
require "tmpdir"

def pass(msg)
  puts "  PASS: #{msg}"
end

def fail(msg)
  puts "  FAIL: #{msg}"
  exit 1
end

puts "Test 1: Loading cabriolet..."
begin
  require "cabriolet"
  pass "loaded cabriolet #{Cabriolet::VERSION}"
rescue LoadError => e
  fail "could not load cabriolet: #{e.message}"
end

puts "Test 2: Native extension availability..."
fail "Cabriolet::Native is not available — the engine did not load" unless Cabriolet::Native.available?

pass "native engine available"

puts "Test 3: Write → read round trip..."
begin
  Dir.mktmpdir do |dir|
    %w[a.txt sub/b.txt sub/deep/c.txt].each do |rel|
      path = File.join(dir, rel)
      FileUtils.mkdir_p(File.dirname(path))
      File.binwrite(path, "cabriolet smoke: #{rel}\n" * (rel.count("/") + 3))
    end

    cab_path = File.join(dir, "smoke.cab")
    compressor = Cabriolet::CAB::Compressor.new
    %w[a.txt sub/b.txt sub/deep/c.txt].each do |rel|
      compressor.add_file(File.join(dir, rel), rel)
    end
    compressor.generate(cab_path)

    decompressor = Cabriolet::CAB::Decompressor.new
    cabinet = decompressor.open(cab_path)
    fail "cabinet listed #{cabinet.files.length} files, expected 3" unless cabinet.files.length == 3

    out_dir = File.join(dir, "out")
    decompressor.extract_all(cabinet, out_dir)
    %w[a.txt sub/b.txt sub/deep/c.txt].each do |rel|
      expected = File.binread(File.join(dir, rel))
      actual = File.binread(File.join(out_dir, rel))
      fail "content mismatch for #{rel}" unless actual == expected
    end
    pass "3 files extracted byte-identical through the native tier"
  end
rescue StandardError => e
  fail "#{e.class}: #{e.message}"
end

puts "Test 4: Error contract..."
begin
  Dir.mktmpdir do |dir|
    bad = File.join(dir, "bad.cab")
    File.binwrite(bad, "not a cabinet at all")
    begin
      Cabriolet::CAB::Decompressor.new.open(bad)
      fail "parsing garbage did not raise"
    rescue Cabriolet::ParseError
      pass "garbage input raises Cabriolet::ParseError"
    end

    missing = File.join(dir, "does-not-exist.cab")
    begin
      Cabriolet::CAB::Decompressor.new.open(missing)
      fail "opening a missing file did not raise"
    rescue Cabriolet::IOError
      pass "missing file raises Cabriolet::IOError"
    end
  end
rescue StandardError => e
  fail "#{e.class}: #{e.message}"
end

puts ""
puts "All tests passed!"
exit 0
