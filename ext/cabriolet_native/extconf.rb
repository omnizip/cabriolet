# frozen_string_literal: true

# The Rust extension targets the CRuby C API through rb_sys/magnus. On
# engines whose C-extension story cannot build it (JRuby has no
# C-extension support; TruffleRuby cannot load magnus-produced
# cdylibs), or when the pure-Ruby backend is requested explicitly,
# emit a no-op Makefile so the source gem installs cleanly — the
# Ruby cabriolet gem falls back to its pure-Ruby reader at runtime.
if ENV["CABRIOLET_PURE_RUBY"] == "1" || ENV["CABRIOLET_NATIVE"] == "0" ||
    RUBY_ENGINE != "ruby"
  File.write("Makefile", <<~MAKEFILE)
    all:
    install:
    clean:
  MAKEFILE
  warn "cabriolet: skipping the Rust extension on #{RUBY_ENGINE} " \
       "(pure-Ruby backend will be used)"
  exit 0
end

require "mkmf"
require "rb_sys/mkmf"

create_rust_makefile("cabriolet/cabriolet_native") do |r|
  # Debug builds in dev, release in production.
  r.profile = ENV.fetch("RB_SYS_CARGO_PROFILE", :dev).to_sym

  # cargo rustc builds dependency cdylibs verbatim; every dylib in the
  # build resolves ruby symbols from the host process at load time, so
  # every link must tolerate undefined symbols. (extconf runs as a
  # subprocess, so this must be baked into the Makefile.)
  if RbConfig::CONFIG["host_os"].include?("darwin")
    r.extra_rustflags = %w[-C link-arg=-Wl,-undefined,dynamic_lookup]
  end

  # Stable API compiled fallback for ruby-head and older Rubies.
  r.use_stable_api_compiled_fallback = true

  r.force_install_rust_toolchain = false
end
