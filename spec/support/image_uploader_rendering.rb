# frozen_string_literal: true

# ImageUploaderField の form partial を描画する。view spec とブラウザ用 fixture の生成で共通に使う
module ImageUploaderRendering
  # 1x1 の PNG。保存済みの画像のプレビューに使う
  PNG_DATA_URL = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg=="

  Attachment = Struct.new(:id, :filename)

  class Resource
    extend ActiveModel::Naming
    include ActiveModel::Conversion

    def self.model_name
      ActiveModel::Name.new(self, nil, "Area")
    end

    def persisted?
      false
    end
  end

  module_function

  def render_form(options: {}, saved_count: 0)
    view = ActionView::Base.with_empty_template_cache.new(
      ActionView::LookupContext.new([File.expand_path("../../app/views", __dir__)]),
      {},
      nil
    )
    resource = Resource.new
    attachments = Array.new(saved_count) { |index| Attachment.new(index + 1, "saved-#{index + 1}.png") }
    data = Struct.new(:attachments).new(attachments)
    field = YummyGuide::Administrate::Fields::ImageUploaderField.new(
      :pictures,
      data,
      :form,
      resource: resource,
      preview_url: ->(_attachment) { PNG_DATA_URL },
      **options
    )
    form_builder = ActionView::Helpers::FormBuilder.new(:area, resource, view, {})

    view.render(
      partial: "fields/yummy_guide_administrate/image_uploader/form",
      locals: { f: form_builder, field: field }
    )
  end
end
