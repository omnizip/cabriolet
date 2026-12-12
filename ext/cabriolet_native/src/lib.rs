//! Magnus binding: the cabriolet CAB reader as a native Ruby
//! extension. `require "cabriolet_ruby"` defines `Cabriolet::Native`
//! with a `Cabinet` class mirroring the Rust API: parse, list
//! folders/files, extract by index or name, search for embedded
//! cabinets, and link multi-cabinet sets.

use cabriolet::cab::structures::CompressionMethod;
use cabriolet::{Cabinet, Format};
use magnus::{function, method, prelude::*, wrap, Error, RArray, RString, Ruby};

/// A parsed cabinet wrapped for Ruby.
#[wrap(class = "Cabriolet::Native::Cabinet", free_immediately)]
struct RCabinet(Cabinet);

fn format_name(format: Format) -> &'static str {
    match format {
        Format::Cab => "cab",
        Format::Chm => "chm",
        Format::Hlp => "hlp",
        Format::Kwaj => "kwaj",
        Format::Szdd => "szdd",
        Format::Lit => "lit",
        Format::Oab => "oab",
        Format::InstallShield => "install_shield",
    }
}

fn method_name(method: CompressionMethod) -> &'static str {
    match method {
        CompressionMethod::None => "none",
        CompressionMethod::MsZip => "mszip",
        CompressionMethod::Quantum => "quantum",
        CompressionMethod::Lzx => "lzx",
        CompressionMethod::Unknown(_) => "unknown",
    }
}

fn error(err: impl std::fmt::Display) -> Error {
    let ruby = Ruby::get().expect("Ruby VM available in extension calls");
    Error::new(ruby.exception_runtime_error(), err.to_string())
}

fn detect(data: RString) -> Option<&'static str> {
    let data = data.to_bytes();
    cabriolet::detect_bytes(&data).map(format_name)
}

fn parse(data: RString) -> Result<RCabinet, Error> {
    let data = data.to_bytes();
    Cabinet::parse(data.to_vec()).map(RCabinet).map_err(error)
}

fn search(data: RString) -> Result<RArray, Error> {
    let data = data.to_bytes();
    let ruby = Ruby::get().expect("Ruby VM available in extension calls");
    let array = ruby.ary_new();
    for cabinet in Cabinet::search(&data) {
        array.push(RCabinet(cabinet))?;
    }
    Ok(array)
}

impl RCabinet {
    /// Raw header fields for model bridging.
    fn set_id(&self) -> u16 {
        self.0.set_id
    }

    fn cabinet_index(&self) -> u16 {
        self.0.cabinet_index
    }

    fn cabinet_size(&self) -> u32 {
        self.0.cabinet_size
    }

    fn data_resv(&self) -> u16 {
        self.0.data_resv
    }

    /// `CFHEADER.flags` (reserve-present / prev / next cabinet bits) —
    /// the engine parses it at offset 30 but does not carry it on the
    /// Cabinet struct, so read it from the retained raw bytes.
    fn flags(&self) -> u16 {
        self.0
            .data
            .get(30..32)
            .map(|b| u16::from_le_bytes(b.try_into().expect("2 bytes")))
            .unwrap_or(0)
    }

    fn folders(&self) -> Result<RArray, Error> {
        let ruby = Ruby::get().expect("Ruby VM available in extension calls");
        let array = ruby.ary_new();
        for folder in &self.0.folders {
            let hash = ruby.hash_new();
            hash.aset("method", method_name(folder.method))?;
            hash.aset("blocks", folder.data_blocks)?;
            hash.aset("level", folder.level)?;
            hash.aset("type_compress", folder.type_compress)?;
            hash.aset("data_start", folder.data_start)?;
            array.push(hash)?;
        }
        Ok(array)
    }

    fn files(&self) -> Result<RArray, Error> {
        let ruby = Ruby::get().expect("Ruby VM available in extension calls");
        let array = ruby.ary_new();
        for file in &self.0.files {
            let hash = ruby.hash_new();
            hash.aset("name", file.name.clone())?;
            hash.aset("size", file.size)?;
            hash.aset("offset", file.folder_offset)?;
            hash.aset("folder_index", file.folder_index)?;
            hash.aset("folder", file.folder)?;
            hash.aset("attribs", file.attributes)?;
            hash.aset("date", file.date)?;
            hash.aset("time", file.time)?;
            array.push(hash)?;
        }
        Ok(array)
    }

    fn extract(&self, index: i64) -> Result<RString, Error> {
        let index =
            usize::try_from(index).map_err(|_| error(format!("negative file index {index}")))?;
        let content = self.0.extract_file(index).map_err(error)?;
        Ok(Ruby::get()
            .expect("Ruby VM available in extension calls")
            .str_from_slice(&content))
    }

    /// One folder decode for the whole cabinet: `[index, bytes]`
    /// pairs in record order (the per-file `extract` re-decodes the
    /// file's folder on every call — quadratic on multi-file folders).
    fn extract_all(&self) -> Result<RArray, Error> {
        let ruby = Ruby::get().expect("Ruby VM available in extension calls");
        let contents = self.0.extract_all().map_err(error)?;
        let array = ruby.ary_new();
        for (index, content) in contents {
            let pair = ruby.ary_new();
            pair.push(i64::try_from(index).unwrap_or(i64::MAX))?;
            pair.push(ruby.str_from_slice(&content))?;
            array.push(pair)?;
        }
        Ok(array)
    }

    fn extract_by_name(&self, name: String) -> Result<Option<RString>, Error> {
        match self.0.files.iter().position(|f| f.name == name) {
            Some(index) => {
                let content = self.0.extract_file(index).map_err(error)?;
                Ok(Some(
                    Ruby::get()
                        .expect("Ruby VM available in extension calls")
                        .str_from_slice(&content),
                ))
            }
            None => Ok(None),
        }
    }

    fn append(&self, other: &RCabinet) -> Result<RCabinet, Error> {
        self.0
            .clone()
            .append(other.0.clone())
            .map(RCabinet)
            .map_err(error)
    }

    fn prepend(&self, other: &RCabinet) -> Result<RCabinet, Error> {
        self.0
            .clone()
            .prepend(other.0.clone())
            .map(RCabinet)
            .map_err(error)
    }
}

#[magnus::init]
fn init(ruby: &Ruby) -> Result<(), Error> {
    // Idempotent: when the Ruby cabriolet gem has already defined the
    // module, the native surface lands under it as Cabriolet::Native.
    let parent = ruby.define_module("Cabriolet")?;
    let module = parent.define_module("Native")?;
    module.define_module_function("detect", function!(detect, 1))?;
    module.define_module_function("parse", function!(parse, 1))?;
    module.define_module_function("search", function!(search, 1))?;

    let cabinet = module.define_class("Cabinet", ruby.class_object())?;
    cabinet.define_method("set_id", method!(RCabinet::set_id, 0))?;
    cabinet.define_method("cabinet_index", method!(RCabinet::cabinet_index, 0))?;
    cabinet.define_method("cabinet_size", method!(RCabinet::cabinet_size, 0))?;
    cabinet.define_method("data_resv", method!(RCabinet::data_resv, 0))?;
    cabinet.define_method("flags", method!(RCabinet::flags, 0))?;
    cabinet.define_method("folders", method!(RCabinet::folders, 0))?;
    cabinet.define_method("files", method!(RCabinet::files, 0))?;
    cabinet.define_method("extract", method!(RCabinet::extract, 1))?;
    cabinet.define_method("extract_all", method!(RCabinet::extract_all, 0))?;
    cabinet.define_method("extract_by_name", method!(RCabinet::extract_by_name, 1))?;
    cabinet.define_method("append", method!(RCabinet::append, 1))?;
    cabinet.define_method("prepend", method!(RCabinet::prepend, 1))?;
    Ok(())
}
