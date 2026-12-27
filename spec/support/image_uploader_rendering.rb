# frozen_string_literal: true

# ImageUploaderField の form partial を描画する。view spec とブラウザ用 fixture の生成で共通に使う
module ImageUploaderRendering
  # 1x1 の PNG。保存済みの画像のプレビューに使う
  PNG_DATA_URL = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg=="

  Attachment = Struct.new(:id, :filename)
  # has_one_attached の値に相当する。url を持つため、preview_url を渡さない場合はこの URL を使う
  SingleAttachment = Struct.new(:id, :filename, :url) do
    def attached?
      true
    end
  end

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

  # data を渡した場合は saved_count を使わない。preview_url: false の場合は field の既定の URL 解決を使う
  # ブロックを渡した場合は、描画後の form builder を渡す(builder の状態を確かめるため)
  def render_form(options: {}, saved_count: 0, data: nil, preview_url: true)
    view = ActionView::Base.with_empty_template_cache.new(
      ActionView::LookupContext.new([File.expand_path("../../app/views", __dir__)]),
      {},
      nil
    )
    resource = Resource.new
    if data.nil?
      attachments = Array.new(saved_count) { |index| Attachment.new(index + 1, "saved-#{index + 1}.png") }
      data = Struct.new(:attachments).new(attachments)
    end
    options = { preview_url: ->(_attachment) { PNG_DATA_URL } }.merge(options) if preview_url
    field = YummyGuide::Administrate::Fields::ImageUploaderField.new(
      :pictures,
      data,
      :form,
      resource: resource,
      **options
    )
    form_builder = ActionView::Helpers::FormBuilder.new(:area, resource, view, {})

    html = view.render(
      partial: "fields/yummy_guide_administrate/image_uploader/form",
      locals: { f: form_builder, field: field }
    )
    yield form_builder if block_given?
    html
  end
end
