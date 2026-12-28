# frozen_string_literal: true

require "spec_helper"

RSpec.describe YummyGuide::Administrate::ImageUploaderCollectionIncludes do
  def build_dashboard(collection_attributes, attachments:)
    model = Class.new
    model.define_singleton_method(:reflect_on_attachment) do |name|
      macro = attachments[name]
      Struct.new(:macro).new(macro) if macro
    end

    dashboard_class = Class.new(YummyGuide::Administrate::ApplicationDashboard) do
      include YummyGuide::Administrate::ImageUploaderCollectionIncludes
    end
    dashboard_class.define_singleton_method(:model) { model }
    dashboard_class.const_set(:ATTRIBUTE_TYPES, {
      title: Administrate::Field::String,
      photos: YummyGuide::Administrate::Fields::ImageUploaderField.with_options(multiple: true),
      thumbnail: YummyGuide::Administrate::Fields::ImageUploaderField
    })
    dashboard_class.const_set(:COLLECTION_ATTRIBUTES, collection_attributes)
    dashboard_class.new
  end

  it "adds the attachments and blobs of the image uploader fields in the collection" do
    dashboard = build_dashboard(%i[title photos thumbnail], attachments: { photos: :has_many_attached, thumbnail: :has_one_attached })

    expect(dashboard.collection_includes).to eq([{ photos_attachments: :blob }, { thumbnail_attachment: :blob }])
  end

  it "does not add the image uploader fields that are not in the collection" do
    dashboard = build_dashboard(%i[title], attachments: { photos: :has_many_attached })

    expect(dashboard.collection_includes).to eq([])
  end

  it "skips the image uploader fields that are not Active Storage attachments" do
    dashboard = build_dashboard(%i[photos], attachments: {})

    expect(dashboard.collection_includes).to eq([])
  end
end
