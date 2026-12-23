require "isodoc/gem_tasks"

files = Dir.glob("lib/**/*.scss")
sources = files.to_h { |f| [f, File.binread(f)] }
begin
  files.each do |f|
    File.write(f, IsoDoc::GemTasks.comment_out_liquid(File.read(f, encoding: "UTF-8")))
  end
  files.each do |f|
    css = f.sub(/\.scss\z/, ".css")
    out = IsoDoc::GemTasks.uncomment_out_liquid(IsoDoc::GemTasks.compile_scss(f))
    File.binwrite(css, out)
    puts css
  end
ensure
  sources.each { |name, content| File.binwrite(name, content) }
end
