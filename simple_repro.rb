require "moxml"
require "leptris"

$stdout.sync = true

XML = File.read(ARGV[0] || "/var/folders/2t/xmdrn2sd2lv2w49dv0zw9_q00000gp/T/mn-ractor20261222-74586-hngwy3/document.xml")
N = (ARGV[1] || "50").to_i

N.times do |i|
  r = Ractor.new(XML, i) do |xml, n|
    d = Moxml.new.parse(xml)
    3.times do |k|
      out = d.to_xml(encoding: "UTF-8", indent: 0, expand_empty: false)
      raise "small #{out.bytesize}" if out.bytesize < 100
      out = d.to_xml(encoding: "UTF-8", indent: 2)
      raise "small2 #{out.bytesize}" if out.bytesize < 100
    end
    [:ok, n]
  end
  p r.value
end
puts "DONE"
