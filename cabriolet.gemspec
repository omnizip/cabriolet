# frozen_string_literal: true

require_relative "lib/cabriolet/version"

Gem::Specification.new do |spec|
  spec.name = "cabriolet"
  spec.version = Cabriolet::VERSION
  spec.authors = ["Ribose Inc."]
  spec.email = ["open.source@ribose.com"]

  spec.summary = "Extract Microsoft Cabinet files, accelerated by a Rust native extension"
  spec.description = <<~DESC
    Cabriolet extracts Microsoft Cabinet (.CAB) files. On CRuby the read path
    runs on a Rust native extension (precompiled per platform, or compiled at
    install via rb-sys); every other engine — and CABRIOLET_PURE_RUBY=1 — falls
    back to the pure-Ruby reader. It supports multiple compression algorithms
    (MSZIP, LZX, Quantum, LZSS).
  DESC
  spec.homepage = "https://github.com/omnizip/cabriolet"
  spec.license = "BSD-3-Clause"
  spec.required_ruby_version = ">= 3.0.0"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["bug_tracker_uri"] = "#{spec.homepage}/issues"
  spec.metadata["documentation_uri"] = "https://rubydoc.info/gems/cabriolet"
  spec.metadata["rubygems_mfa_required"] = "true"

  # The Rust extension (rb-sys/magnus) defines Cabriolet::Native.
  spec.extensions = ["ext/cabriolet_native/extconf.rb"]

  # Specify which files should be added to the gem when it is released.
  spec.files = Dir.glob("{lib,exe,ext}/**/*") + %w[
    README.adoc
    LICENSE
    Cargo.toml
    Cargo.lock
  ]
  spec.files.reject! { |f| File.directory?(f) }
  spec.files.reject! { |f| f.include?("/target/") || f.start_with?("target/") }
  # Compiled artifacts never ship in the source gem: rake-compiler
  # stages the extension into the platform gems.
  spec.files.reject! { |f| f =~ /\.(dll|so|dylib|lib|bundle)\Z/ }
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  # Runtime dependencies
  # Floors are the latest stable release of each gem's latest minor line.
  spec.add_dependency "bindata", "~> 3.0.1"
  spec.add_dependency "fractor", "~> 0.1.11"
  # Build/runtime dependency of the native extension (extconf requires
  # rb_sys/mkmf at source-gem install time).
  spec.add_dependency "rb_sys", "~> 0.9.130"
  spec.add_dependency "thor", "~> 1.5.0"
end
