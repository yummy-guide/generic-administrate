# frozen_string_literal: true

RSpec.describe "image uploader assets" do
  let(:engine_source) do
    File.read(File.expand_path("../../../lib/yummy_guide/administrate/engine.rb", __dir__))
  end

  let(:components_source) do
    File.read(File.expand_path("../../../app/assets/stylesheets/yummy_guide_administrate/components.scss", __dir__))
  end

  it "registers the javascript for precompilation" do
    expect(engine_source).to include("yummy_guide_administrate/image_uploader.js")
  end

  it "imports the stylesheet from components" do
    expect(components_source).to include('@import "image_uploader";')
  end
end
