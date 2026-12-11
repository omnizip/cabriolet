# frozen_string_literal: true

module Cabriolet
  module CAB
    # Builds the Ruby Models::Cabinet graph from the Rust engine's
    # listing (Cabriolet::Native::Cabinet). The models keep every
    # downstream consumer working — extraction reads content through
    # the engine via the native fast path, list/CLI/validator code
    # sees the same attribute surface the BinData parser produces.
    module NativeBridge
      module_function

      # Parse a cabinet file through the Rust engine.
      #
      # @param filename [String] Path to the CAB file
      # @return [Models::Cabinet]
      def cabinet_for(filename)
        bytes = ::File.binread(filename)
        native = ::Cabriolet::Native.parse(bytes)
        build_models(native, filename, bytes)
      end

      # Bridge an already-parsed native cabinet (the search flow).
      #
      # @param native [Cabriolet::Native::Cabinet]
      # @param filename [String]
      # @param bytes [String] the raw bytes the native cabinet parsed
      # @return [Models::Cabinet]
      def build_models(native, filename, bytes)
        cabinet = Models::Cabinet.new(filename)
        cabinet.length = native.cabinet_size
        cabinet.set_id = native.set_id
        cabinet.set_index = native.cabinet_index
        # The Ruby models use the flags for has_prev?/has_next?; the
        # engine does not expose them, and the always-link merge means
        # they carry no extraction behavior.
        cabinet.flags = 0
        cabinet.set_blocks_info(0, native.data_resv)

        native.folders.each do |folder|
          model = Models::Folder.new(cabinet, folder["data_start"])
          model.comp_type = folder["type_compress"]
          model.num_blocks = folder["blocks"]
          cabinet.folders << model
        end

        native.files.each_with_index do |file, index|
          model = Models::File.new
          model.filename = file["name"]
          model.length = file["size"]
          model.offset = file["folder"]
          model.folder_index = file["folder_index"]
          model.folder = cabinet.folders[file["folder"]] if
            file["folder"] < cabinet.folders.length
          model.attribs = file["attribs"]
          assign_datetime(model, file["date"], file["time"])
          model.native_index = index
          cabinet.files << model
        end

        # Content lookups go straight back into the engine; the bytes
        # stay for byte-level consumers (checksum validators, salvage).
        cabinet.native_cabinet = native
        cabinet.native_bytes = bytes
        cabinet
      end

      # Decode the DOS date/time words (the Ruby parser's math).
      def assign_datetime(model, date_word, time_word)
        model.date_d = date_word & 0x1F
        model.date_m = (date_word >> 5) & 0x0F
        model.date_y = 1980 + ((date_word >> 9) & 0x7F)
        model.time_h = (time_word >> 11) & 0x1F
        model.time_m = (time_word >> 5) & 0x3F
        model.time_s = (time_word & 0x1F) * 2
      end
    end
  end
end
