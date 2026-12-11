# frozen_string_literal: true

module Cabriolet
  # The Rust engine tier (the cabriolet_ruby gem). When present, the
  # CAB read path routes through Cabriolet::Native::Cabinet at native
  # speed; when absent (gem not installed, non-CRuby engine, or
  # CABRIOLET_PURE_RUBY=1), everything falls back to the pure-Ruby
  # reader transparently.
  #
  # The magnus extension defines the Cabriolet::Native module itself —
  # this file only REOPENS it for the availability probe, so load
  # order never matters.
  module Native
    class << self
      # Whether the Rust engine is loaded and usable. Probed once.
      def available?
        return @available unless @available.nil?

        @available = begin
          require "cabriolet_ruby"
          defined?(Cabriolet::Native::Cabinet) ? true : false
        rescue LoadError
          false
        end
      end
    end
  end
end
