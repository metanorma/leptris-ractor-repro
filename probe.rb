require_relative "lutaml_shim"

require "timeout"
require "tmpdir"

$stdout.sync = true

require "metanorma"
require "metanorma/standoc"
require "metanorma/generic"

# Production ships precompiled CSS and has no sassc-embedded; emulate the
# production CSS path in this dev bundle.
module IsoDoc
  class Convert
    def sassc_available?
      false
    end
  end
end

if ENV["DISABLE_LEPTRIS_FAST"] == "1" && defined?(Leptris::XML::NATIVE_FAST)
  Leptris::XML.send(:remove_const, :NATIVE_FAST)
  warn "[probe] disabled Leptris::XML::NATIVE_FAST"
end
warn "[probe] loaded"
Metanorma::Compile::RactorSeal.seal!
warn "[probe] sealed"

workdir = Dir.mktmpdir("mn-ractor")
src = File.join(workdir, "document.adoc")
File.write(src, <<~ADOC)
= Test document
A
:docfile: test.adoc
:novalid:
:no-isobib:

== Clause 1

Text *bold* and a footnote:[note].
ADOC
src = src.freeze

port = Ractor::Port.new
warn "[probe] spawning"
ractor = Ractor.new(port, src) do |p, source|
  begin
    warn "[probe] worker start"
    c = Metanorma::Compile.new
    c.compile(source, type: "generic", agree_to_terms: true,
              output_dir: File.dirname(source))
    p.send([:ok, c.errors])
  rescue Exception => e
    p.send([:err, e.class.name, e.message[0, 400], (e.backtrace || [])[0, 15]])
  end
end
warn "[probe] spawned, receiving"

msg = begin
  Timeout.timeout(600) { port.receive }
rescue Timeout::Error
  [:timeout]
end
puts msg.inspect
puts "files: #{Dir.glob(File.join(workdir, '*')).map { |f| File.basename(f) }.inspect}"
