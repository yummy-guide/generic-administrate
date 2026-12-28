# frozen_string_literal: true

require "spec_helper"
require "nokogiri"
require_relative "../../../support/image_uploader_rendering"

RSpec.describe "fields/yummy_guide_administrate/image_uploader/_form" do
  def render_fragment(**args)
    Nokogiri::HTML.fragment(ImageUploaderRendering.render_form(**args))
  end

  it "sets the enclosing form to multipart so that the selected files are sent" do
    multipart = nil
    ImageUploaderRendering.render_form(options: { multiple: true }) { |form_builder| multipart = form_builder.multipart? }

    expect(multipart).to be(true)
  end

  it "renders a multiple file input with the max uploads attribute" do
    fragment = render_fragment(options: { multiple: true, max_uploads: 3 })
    uploader = fragment.at_css("[data-behavior='image-uploader']")
    input = fragment.at_css("input[type='file']")

    expect(uploader["data-max-uploads"]).to eq("3")
    expect(uploader["data-multiple"]).to eq("true")
    expect(input["name"]).to eq("area[pictures][]")
    expect(input["accept"]).to eq("image/*")
    expect(input.key?("multiple")).to be(true)
    expect(fragment.at_css("label")["for"]).to eq(input["id"])
  end

  it "omits data-max-uploads and renders data-max-new-uploads when the total is unlimited" do
    fragment = render_fragment(options: { multiple: true, max_uploads: :unlimited, max_new_uploads: 3 })
    uploader = fragment.at_css("[data-behavior='image-uploader']")

    expect(uploader.key?("data-max-uploads")).to be(false)
    expect(uploader["data-max-new-uploads"]).to eq("3")
    expect(fragment.at_css(".yummy-guide-administrate-image-uploader__limit").text).to eq("(1回に最大3枚)")
  end

  it "does not render the limit label when there is no limit" do
    fragment = render_fragment(options: { multiple: true, max_uploads: :unlimited })
    uploader = fragment.at_css("[data-behavior='image-uploader']")

    expect(uploader.key?("data-max-uploads")).to be(false)
    expect(uploader.key?("data-max-new-uploads")).to be(false)
    expect(fragment.at_css(".yummy-guide-administrate-image-uploader__limit")).to be_nil
  end

  it "renders a single file input when not multiple" do
    fragment = render_fragment
    input = fragment.at_css("input[type='file']")

    expect(fragment.at_css("[data-behavior='image-uploader']")["data-max-uploads"]).to eq("1")
    expect(input["name"]).to eq("area[pictures]")
    expect(input.key?("multiple")).to be(false)
  end

  # 各サービスの既存の圧縮処理(picture_previews.js)が反応しないことを確認する
  it "does not add data-picture-input to the file input" do
    expect(render_fragment.at_css("[data-picture-input]")).to be_nil
  end

  it "renders saved attachments with purge checkboxes" do
    fragment = render_fragment(options: { multiple: true }, saved_count: 2)
    checkboxes = fragment.css("input[type='checkbox'][name='area[pictures_purge_ids][]']")

    expect(fragment.css("[data-role='image-uploader-saved']").size).to eq(2)
    expect(checkboxes.map { |checkbox| checkbox["value"] }).to eq(%w[1 2])
  end

  it "uses the attachment url when preview_url is not given" do
    data = ImageUploaderRendering::SingleAttachment.new(7, "saved.png", "/files/saved.png")
    fragment = render_fragment(data: data, preview_url: false)

    expect(fragment.at_css("[data-role='image-uploader-saved'] img")["src"]).to eq("/files/saved.png")
  end

  it "renders a saved has_one attachment" do
    data = ImageUploaderRendering::SingleAttachment.new(7, "saved.png", "/files/saved.png")
    fragment = render_fragment(data: data)
    checkbox = fragment.at_css("input[type='checkbox'][name='area[pictures_purge_ids][]']")

    expect(fragment.css("[data-role='image-uploader-saved']").size).to eq(1)
    expect(fragment.at_css("[data-role='image-uploader-saved'] img")["src"]).to eq(ImageUploaderRendering::PNG_DATA_URL)
    expect(checkbox["value"]).to eq("7")
  end
end
