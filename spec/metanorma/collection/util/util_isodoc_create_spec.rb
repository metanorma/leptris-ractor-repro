# frozen_string_literal: true

require_relative "../../../spec_helper"

require "metanorma"

RSpec.describe Metanorma::Collection::Util do
  it "creates the collection converter with the document HTML engine" do
    # The collection helper surface (docid_prefix, info, meta, parse,
    # populate_template, xref_init, ...) is implemented on the document
    # HTML engine converter (metanorma/metanorma#1763); no engine pin.
    conv = described_class.isodoc_create(:standoc, "en", "Latn", nil)

    expect(conv).to be_a(Metanorma::Core::DocumentHtmlConverter)
  end
end
