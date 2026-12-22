# frozen_string_literal: true

require "spec_helper"
require "metanorma/core/document_html_converter"

# Metanorma::Collection reads its helper surface (docid_prefix, info,
# meta, parse, populate_template, xref_init, ...) off the converter; the
# document HTML engine implements it (metanorma/metanorma#1763), so the
# collection entry points resolve the flavor default engine and pin
# nothing.
RSpec.describe "Metanorma::Collection document HTML engine" do # rubocop:disable RSpec/DescribeClass
  let(:flavor) { :standoc }

  def manifest_isodoc(flavor)
    compile = instance_double(Metanorma::Compile, load_flavor: nil)
    collection = instance_double(Metanorma::Collection, compile: compile)
    manifest = Metanorma::Collection::Manifest.allocate
    { collection: collection, flavor: flavor, lang: "en",
      script: "Latn" }.each do |name, value|
      manifest.instance_variable_set(:"@#{name}", value)
    end
    manifest.send(:load_isodoc)
    manifest.instance_variable_get(:@isodoc)
  end

  it "has a flavor default of the document engine" do
    expect(Metanorma::Core::Flavors.table
      .engine_for(flavor, kind: :html_engine)).to eq(:document)
  end

  describe "Util.load_isodoc" do
    subject(:conv) do
      Metanorma::Collection::Util.load_isodoc(flavor, presxml: false)
    end

    it { is_expected.to be_a(Metanorma::Core::DocumentHtmlConverter) }
  end

  describe "Util.isodoc_create" do
    subject(:conv) do
      Metanorma::Collection::Util
        .isodoc_create(flavor, "en", "Latn", nil, presxml: false)
    end

    it "asks Isodoc.create without an engine override" do
      allow(Metanorma::Core::Isodoc).to receive(:create).and_return(:conv)
      Metanorma::Collection::Util.isodoc_create(flavor, "en", "Latn", nil,
                                                presxml: false)
      expect(Metanorma::Core::Isodoc).to have_received(:create)
        .with(flavor, hash_excluding(:html_engine))
    end

    it { is_expected.to be_a(Metanorma::Core::DocumentHtmlConverter) }
  end

  describe "Manifest#load_isodoc" do
    it "resolves to the document HTML converter" do
      expect(manifest_isodoc(flavor))
        .to be_a(Metanorma::Core::DocumentHtmlConverter)
    end
  end

  describe "the collection surface on the document engine" do
    subject(:conv) do
      Metanorma::Collection::Util
        .isodoc_create(flavor, "en", "Latn", nil, presxml: false)
    end

    it "exposes the docid, metadata and rendering helpers" do
      aggregate_failures do
        expect(conv).to respond_to(:docid_prefix, :info, :meta, :parse,
                                   :populate_template, :xref_init, :i18n,
                                   :ns, :to_xml)
        expect(conv.meta).to be_a(IsoDoc::Metadata)
        expect(conv.i18n).to be_a(IsoDoc::I18n)
      end
    end

    it "prefixes and nbsp-joins a document identifier" do
      expect(conv.docid_prefix(nil, "ISO 123:2001".dup))
        .to eq("ISO\u00a0123:2001")
    end
  end
end
