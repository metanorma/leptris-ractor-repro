# leptris: `fast_element_xml` segfault in a non-main Ractor

Minimal reproduction for an intermittent segfault in leptris'
Ractor-safe native fast path while metanorma compiles a document inside a
non-main Ractor.

## Environment

- Ruby 4.0.7 (arm64-darwin23, macOS)
- leptris **1.10.9.1** (the release that made the `fast_serialize` scratch
  Ractor-local for #2420)
- moxml 0.6.63 (main@a3153b8) — leptris adapter, `NATIVE_FAST` enabled
- metanorma, branch `probe/ractor-moxml` of
  https://github.com/metanorma/metanorma (merge of PRs #1913 + #1887 +
  the Ractor compile fixes)

## What happens

`Metanorma::Compile#compile` runs in a `Ractor` (as it will for fractor
workers). Compilation sometimes crashes with:

```
.../moxml/adapter/leptris/serialize.rb:65: [BUG] Segmentation fault at 0x0000000000000000
ruby 4.0.7 (2026-09-15 revision 229531a6cf) +PRISM [arm64-darwin23]

-- Control frame information -----------------------------------------------
c:0027 CFUNC  :fast_element_xml
c:0026 METHOD .../moxml/adapter/leptris/serialize.rb:65  safe_element_to_xml
...
c:0016 METHOD .../metanorma/converter/utils.rb:89  to_xml
c:0015 METHOD .../metanorma/converter/base.rb:48  document1
...
```

See `crash.log` for the full report.

The crash is **intermittent**: some runs pass this stage; it only shows up
with `Leptris::XML::NATIVE_FAST` defined (i.e. the native fast serializer).
Removing the constant (`DISABLE_LEPTRIS_FAST=1`) forces the FFI path
(`serialize_into_string`) and the compile does not crash there.

## Reproduction

The `metanorma-probe` branch of this repo is the metanorma source tree at
the probe state (a merge of metanorma PRs #1913 `fix/noko-moxml-1872` and
#1887 `feat/ractor-seal` plus the Ractor compile fixes).

```sh
git clone -b metanorma-probe https://github.com/metanorma/leptris-ractor-repro
cd leptris-ractor-repro
bundle install
bundle exec ruby compile_scss.rb   # compile the precompiled CSS twins (release layout)
bundle exec ruby probe.rb          # runs the compile in a Ractor
```

`probe.rb` prints `[:ok, errors]` on a clean run, or the worker dies with
the segfault (the run then reports `[:timeout]`).

`probe.rb` preloads `lutaml_shim.rb` (a workaround for an unrelated open
lutaml Ractor bug — lutaml/lutaml#1800) and emulates the production CSS
path (metanorma releases ship precompiled CSS; `sassc-embedded` is a dev
dependency only).

## What we tried that does NOT reproduce (with leptris 1.10.9.1)

`simple_repro.rb` — in a worker Ractor: parse a real metanorma semantic
document (1.6 KB) with `Moxml.new.parse` and `to_xml` in a loop; parse and
drop the document, GC, serialize a root; mutate text and serialize;
transient documents with GC; 8 concurrent Ractors serializing 20 times
each. None crash.

The crash needs the in-memory document state produced by metanorma's
compile (a parsed document that has been through the cleanup passes) —
not just the serialized bytes.

## Notes for a fix/spec

- `fast_serialize()`'s scratch (`struct native_scratch` in
  `ext/leptris/native/native.c`) is stored in Ruby's ractor-local storage
  (`rb_ractor_local_storage_ptr`). That is per-Ractor, not per-thread; a
  Ractor may run several Ruby threads (`WorkersPool` in metanorma), so a
  per-thread buffer (or a lock, or a per-call allocation) would also be
  needed if that is the remaining race.
- The crash report at the time reports `Ruby thread count for this ractor: 2`.
- The crashing call is `Moxml::Adapter::Leptris::Serialize#safe_element_to_xml`
  → `Leptris::XML::Native.fast_element_xml(c_ptr.address, indent, !no_decl, encoding)`
  during `serialize_document` of the semantic XML document.
