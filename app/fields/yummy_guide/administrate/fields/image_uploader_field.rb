# frozen_string_literal: true

require "administrate/field/base"

module YummyGuide
  module Administrate
    module Fields
      class ImageUploaderField < ::Administrate::Field::Base
        DEFAULT_MAX_UPLOADS = 5
        DEFAULT_ACCEPT = "image/*"
        UNLIMITED = :unlimited

        def self.field_type
          "yummy_guide_administrate/image_uploader"
        end

        def attachments
          @attachments ||=
            # has_one_attached の値は、持っていないメソッドを添付・blob に渡すため、attachments にも応答する。
            # attachments で判定すると blob の添付の一覧を DB から読むため、先に 1 枚の値かを判定する。
            # 選んだ画像は保存前でも添付として作られるため、保存に失敗して再表示したときに出さないよう、保存済みの添付だけを返す
            if data.respond_to?(:attachment)
              data.attached? && data.attachment.persisted? ? [data] : []
            elsif data.respond_to?(:attachments)
              data.attachments.to_a
            elsif data.respond_to?(:attached?) && data.attached?
              [data]
            else
              []
            end
        end

        def multiple?
          resolve_option(:multiple) == true
        end

        # multiple: false の場合は 1 枚に固定する。max_uploads: :unlimited の場合は nil(上限なし)を返す
        def max_uploads
          return 1 unless multiple?

          resolved = resolve_option(:max_uploads)
          return nil if resolved == UNLIMITED

          resolved = DEFAULT_MAX_UPLOADS if resolved.blank?

          [resolved.to_i, 1].max
        end

        # 1 回の保存で新しく選べる枚数。保存済みの画像は数えない。指定が無い場合は nil(制限なし)を返す
        def max_new_uploads
          return unless multiple?

          resolved = resolve_option(:max_new_uploads)
          return if resolved.blank?

          [resolved.to_i, 1].max
        end

        def limit_label
          labels = []
          labels << "最大#{max_uploads}枚" if max_uploads
          labels << "1回に最大#{max_new_uploads}枚" if max_new_uploads
          return if labels.empty?

          "(#{labels.join('・')})"
        end

        def accept
          resolve_option(:accept) || DEFAULT_ACCEPT
        end

        def input_name
          resolve_option(:input_name) || (multiple? ? "#{resource_param_key}[#{attribute}][]" : "#{resource_param_key}[#{attribute}]")
        end

        def input_id
          "#{resource_param_key}_#{attribute}"
        end

        def purge_input_name
          resolve_option(:purge_input_name) || "#{resource_param_key}[#{attribute}_purge_ids][]"
        end

        def attachment_label(attachment)
          return attachment.filename.to_s if attachment.respond_to?(:filename)

          attachment.to_s
        end

        def attachment_identifier(attachment)
          return attachment.id if attachment.respond_to?(:id) && attachment.id.present?
          return attachment.blob_id if attachment.respond_to?(:blob_id) && attachment.blob_id.present?

          nil
        end

        def attachment_url(attachment, view_context:)
          resolve_attachment_url(:attachment_url, attachment, view_context: view_context) || preview_url(attachment, view_context: view_context)
        end

        def preview_url(attachment, view_context:)
          resolve_attachment_url(:preview_url, attachment, view_context: view_context) || default_attachment_url(attachment, view_context: view_context)
        end

        private

        def resource_param_key
          resource.class.model_name.param_key
        end

        def resolve_option(name)
          option = options[name]
          if option.respond_to?(:call)
            return option.call if option.arity.zero?
            return option.call(resource) if option.arity == 1

            return option.call(resource, attribute, data)
          end

          option
        end

        def resolve_attachment_url(name, attachment, view_context:)
          resolver = options[name]
          return unless resolver.respond_to?(:call)

          case resolver.arity
          when 0
            resolver.call
          when 1
            resolver.call(attachment)
          else
            resolver.call(attachment, view_context)
          end
        end

        def default_attachment_url(attachment, view_context:)
          url = stored_file_url(attachment)
          return url if url.present?
          return view_context.rails_blob_path(attachment, only_path: true) if attachment.respond_to?(:blob)

          nil
        rescue StandardError
          nil
        end

        # 保存先がディスクで ActiveStorage::Current.url_options が無い場合など、URL を作れないときは nil を返す
        def stored_file_url(attachment)
          return unless attachment.respond_to?(:url)

          attachment.url
        rescue StandardError
          nil
        end
      end
    end
  end
end
