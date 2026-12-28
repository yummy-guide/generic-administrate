# frozen_string_literal: true

module YummyGuide
  module Administrate
    # dashboard に include すると、一覧の画面で ImageUploaderField の欄の添付と blob を、行ごとではなくまとめて読み込む。
    # Administrate は欄の名前をそのまま includes に渡すが、Active Storage の関連の名前は
    # <欄>_attachments(複数枚)・<欄>_attachment(1 枚)のため、関連の名前に置き換えて足す
    module ImageUploaderCollectionIncludes
      def collection_includes
        super + image_uploader_collection_includes
      end

      private

      def image_uploader_collection_includes
        collection_attributes.filter_map do |attribute|
          field = attribute_type_for(attribute)
          field = field.deferred_class if field.respond_to?(:deferred_class)
          next unless field.is_a?(Class) && field <= YummyGuide::Administrate::Fields::ImageUploaderField

          reflection = self.class.model.reflect_on_attachment(attribute)
          next unless reflection

          association = reflection.macro == :has_many_attached ? :"#{attribute}_attachments" : :"#{attribute}_attachment"
          { association => :blob }
        end
      end
    end
  end
end
