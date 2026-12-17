# frozen_string_literal: true

require "spec_helper"

RSpec.describe YummyGuide::Administrate::Fields::ImageUploaderField do
  before do
    stub_const("SpecImageUploaderResource", Class.new do
      extend ActiveModel::Naming
    end)
  end

  def build_field(data: nil, **options)
    described_class.new(:pictures, data, :form, resource: SpecImageUploaderResource.new, **options)
  end

  describe "#multiple?" do
    it "is false unless multiple: true is given" do
      expect(build_field.multiple?).to be(false)
      expect(build_field(multiple: false).multiple?).to be(false)
      expect(build_field(multiple: true).multiple?).to be(true)
    end
  end

  describe "#max_uploads" do
    it "defaults to 5 when multiple" do
      expect(build_field(multiple: true).max_uploads).to eq(5)
    end

    it "uses the max_uploads option when multiple" do
      expect(build_field(multiple: true, max_uploads: 3).max_uploads).to eq(3)
      expect(build_field(multiple: true, max_uploads: ->(_resource) { 2 }).max_uploads).to eq(2)
    end

    it "is fixed to 1 when not multiple" do
      expect(build_field(max_uploads: 3).max_uploads).to eq(1)
    end
  end

  describe "#input_name" do
    it "uses an array param when multiple" do
      expect(build_field(multiple: true).input_name).to eq("spec_image_uploader_resource[pictures][]")
    end

    it "uses a single param when not multiple" do
      expect(build_field.input_name).to eq("spec_image_uploader_resource[pictures]")
    end

    it "can be overridden" do
      expect(build_field(input_name: "custom[pictures][]").input_name).to eq("custom[pictures][]")
    end
  end

  describe "#purge_input_name" do
    it "defaults to <attribute>_purge_ids" do
      expect(build_field.purge_input_name).to eq("spec_image_uploader_resource[pictures_purge_ids][]")
    end
  end

  describe "#accept" do
    it "defaults to image/*" do
      expect(build_field.accept).to eq("image/*")
      expect(build_field(accept: "image/png").accept).to eq("image/png")
    end
  end

  describe "#attachments" do
    it "returns attachments of a has_many_attached value" do
      attachment = Object.new
      data = Struct.new(:attachments).new([attachment])

      expect(build_field(data: data).attachments).to eq([attachment])
    end

    it "wraps an attached has_one_attached value" do
      data = Struct.new(:attached?).new(true)

      expect(build_field(data: data).attachments).to eq([data])
    end

    it "returns an empty list when nothing is attached" do
      expect(build_field(data: Struct.new(:attached?).new(false)).attachments).to eq([])
      expect(build_field(data: nil).attachments).to eq([])
    end
  end
end
