# frozen_string_literal: true

module YummyGuide
  module Administrate
    # ImageUploaderField の画像の保存と、削除にチェックした画像の削除を、レコードの保存と合わせて行う。
    # 画像は、ほかの入力を含めた保存が成功した場合だけ削除する。
    module ImageUploaderSaving
      extend ActiveSupport::Concern

      private

      # 戻り値は [保存できたか, 表示に使うレコード]。
      # images は { 添付名 => { uploads: 新しい画像, purge_ids: 削除にチェックした添付の ID } }。
      # reload は、保存に失敗したときにレコードを DB から読み直す処理。省略時は resource.class.find(resource.id)。
      #
      # 外側のトランザクションの中で呼ばれても、この中の保存だけを取り消せるよう、requires_new: true を付ける。
      # 添付は destroy で削除し、ファイルはトランザクションが確定した後にジョブ(purge_later)で削除される。
      def save_with_image_uploads(resource, attributes:, images:, reload: nil)
        success = false

        ActiveRecord::Base.transaction(requires_new: true) do
          resource.assign_attributes(attributes)
          images.each do |name, image|
            apply_image_uploads(resource, name, uploads: image[:uploads], purge_ids: image[:purge_ids])
          end
          success = resource.save
          raise ActiveRecord::Rollback unless success
        end

        return [true, resource] if success

        [false, reload_with_input(resource, attributes, reload)]
      end

      def apply_image_uploads(resource, name, uploads:, purge_ids:)
        uploads = Array(uploads).reject(&:blank?)
        purge_ids = Array(purge_ids).reject(&:blank?).map(&:to_s)
        attached = resource.public_send(name)

        if resource.class.reflect_on_attachment(name).macro == :has_many_attached
          if purge_ids.present?
            # 保存時の枚数の検証で、削除する画像が数に入らないよう、attach の前に削除する
            attached.attachments.where(id: purge_ids).destroy_all
            # 読み込み済みの関連に削除した画像が残っていると、attach で元に戻るため読み直す
            resource.public_send("#{name}_attachments").reset
            resource.public_send("#{name}_blobs").reset
          end
          attached.attach(uploads) if uploads.present?
        elsif uploads.present?
          attached.attach(uploads.first)
        elsif purge_ids.include?(attached.attachment&.id.to_s)
          # 画面を開いた後にほかの人が差し替えた画像を消さないよう、ID が今の画像と一致する場合だけ削除する
          attached.attachment.destroy
          resource.association(:"#{name}_attachment").reset
        end
      end

      # 画像を DB の状態で表示するため、読み直してから入力した値とエラーを戻す。
      # 関連(*_ids)は代入した時点で DB に書き込まれるため、トランザクションの中で戻してから取り消す
      def reload_with_input(resource, attributes, reload)
        errors = resource.errors
        reloaded = nil

        ActiveRecord::Base.transaction(requires_new: true) do
          reloaded = reload ? reload.call : resource.class.find(resource.id)
          reloaded.assign_attributes(attributes)
          raise ActiveRecord::Rollback
        end

        reloaded.errors.merge!(errors)
        reloaded
      end
    end
  end
end
