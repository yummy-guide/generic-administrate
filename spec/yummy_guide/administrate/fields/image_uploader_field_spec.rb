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
      expect(build_field(max_uploads: :unlimited).max_uploads).to eq(1)
    end

    it "is nil (unlimited) when max_uploads: :unlimited and multiple" do
      expect(build_field(multiple: true, max_uploads: :unlimited).max_uploads).to be_nil
    end
  end

  describe "#max_new_uploads" do
    it "is nil (no limit) unless given" do
      expect(build_field(multiple: true).max_new_uploads).to be_nil
    end

    it "uses the max_new_uploads option when multiple" do
      expect(build_field(multiple: true, max_new_uploads: 3).max_new_uploads).to eq(3)
      expect(build_field(multiple: true, max_new_uploads: ->(_resource) { 2 }).max_new_uploads).to eq(2)
    end

    it "is nil when not multiple" do
      expect(build_field(max_new_uploads: 3).max_new_uploads).to be_nil
    end
  end

  describe "#limit_label" do
    it "shows only the limits that are set" do
      expect(build_field(multiple: true).limit_label).to eq("(最大5枚)")
      expect(build_field(multiple: true, max_uploads: :unlimited, max_new_uploads: 3).limit_label).to eq("(1回に最大3枚)")
      expect(build_field(multiple: true, max_new_uploads: 3).limit_label).to eq("(最大5枚・1回に最大3枚)")
      expect(build_field(multiple: true, max_uploads: :unlimited).limit_label).to be_nil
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

    it "wraps a has_one_attached value without reading the attachments of its blob" do
      data = Struct.new(:attachment, :attached?).new(Struct.new(:persisted?).new(true), true)
      data.define_singleton_method(:attachments) { raise "attachments of the blob must not be read" }

      expect(build_field(data: data).attachments).to eq([data])
    end

    it "does not return a has_one_attached value whose attachment is not saved yet" do
      data = Struct.new(:attachment, :attached?).new(Struct.new(:persisted?).new(false), true)

      expect(build_field(data: data).attachments).to eq([])
    end

    it "returns an empty list for a has_one_attached value without an attachment" do
      data = Struct.new(:attachment, :attached?).new(nil, false)

      expect(build_field(data: data).attachments).to eq([])
    end

    it "returns an empty list when nothing is attached" do
      expect(build_field(data: Struct.new(:attached?).new(false)).attachments).to eq([])
      expect(build_field(data: nil).attachments).to eq([])
    end
  end

  describe "#preview_url" do
    let(:view_context) { double("view_context") }

    it "uses the url of the attachment when it can be generated" do
      attachment = Struct.new(:url, :blob).new("https://example.com/image.png", Object.new)

      expect(view_context).not_to receive(:rails_blob_path)
      expect(build_field.preview_url(attachment, view_context: view_context)).to eq("https://example.com/image.png")
    end

    it "falls back to rails_blob_path when the url cannot be generated" do
      attachment = Struct.new(:blob).new(Object.new)
      attachment.define_singleton_method(:url) { raise ArgumentError, "Cannot generate URL" }
      allow(view_context).to receive(:rails_blob_path).with(attachment, only_path: true).and_return("/rails/active_storage/blobs/image.png")

      expect(build_field.preview_url(attachment, view_context: view_context)).to eq("/rails/active_storage/blobs/image.png")
    end

    it "returns nil when neither the url nor rails_blob_path can be generated" do
      attachment = Struct.new(:blob).new(Object.new)
      attachment.define_singleton_method(:url) { raise ArgumentError, "Cannot generate URL" }
      allow(view_context).to receive(:rails_blob_path).and_raise(ArgumentError)

      expect(build_field.preview_url(attachment, view_context: view_context)).to be_nil
    end
  end
end
