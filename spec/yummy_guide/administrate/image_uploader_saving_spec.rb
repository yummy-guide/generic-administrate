# frozen_string_literal: true

require "spec_helper"
require "active_record"

# DB と Active Storage は使わず、テスト用の代わりのオブジェクトで、呼び出す順番と引数を確かめる。
RSpec.describe YummyGuide::Administrate::ImageUploaderSaving do
  subject(:host) do
    Class.new do
      include YummyGuide::Administrate::ImageUploaderSaving

      def save(...)
        save_with_image_uploads(...)
      end
    end.new
  end

  let(:calls) { [] }
  let(:transaction_options) { [] }

  before do
    allow(ActiveRecord::Base).to receive(:transaction) do |**options, &block|
      transaction_options << options
      calls << :transaction_begin
      block.call
      calls << :transaction_commit
    rescue ActiveRecord::Rollback
      calls << :transaction_rollback
    end
  end

  def resource_class(macro)
    reflection = double("reflection", macro: macro)
    double("resource class", reflect_on_attachment: reflection)
  end

  def build_resource(klass, save_result:, errors: double("errors"))
    resource = double("resource", class: klass, errors: errors)
    allow(resource).to receive(:assign_attributes) { |attributes| calls << [:assign_attributes, attributes] }
    allow(resource).to receive(:save) do
      calls << :save
      save_result
    end
    resource
  end

  describe "複数枚(has_many_attached)" do
    let(:klass) { resource_class(:has_many_attached) }
    let(:checked) { double("checked attachments") }
    let(:attachments) { double("attachments") }
    let(:attached) { double("attached many", attachments: attachments) }
    let(:attachments_association) { double("picture_attachments") }
    let(:blobs_association) { double("picture_blobs") }

    def setup_attachments(resource)
      allow(resource).to receive(:picture).and_return(attached)
      allow(resource).to receive(:picture_attachments).and_return(attachments_association)
      allow(resource).to receive(:picture_blobs).and_return(blobs_association)
      allow(attachments).to receive(:where) do |conditions|
        calls << [:where, conditions]
        checked
      end
      allow(checked).to receive(:destroy_all) { calls << :destroy_all }
      allow(attachments_association).to receive(:reset) { calls << :reset_attachments }
      allow(blobs_association).to receive(:reset) { calls << :reset_blobs }
      allow(attached).to receive(:attach) { |uploads| calls << [:attach, uploads] }
    end

    it "保存が成功すると、トランザクションの中で、attach の前に添付を削除し、purge は呼ばない" do
      resource = build_resource(klass, save_result: true)
      setup_attachments(resource)
      expect(checked).not_to receive(:purge)
      expect(checked).not_to receive(:purge_later)

      result = host.save(
        resource,
        attributes: { name: "new" },
        images: { picture: { uploads: ["", "file"], purge_ids: ["", 10] } }
      )

      expect(result).to eq([true, resource])
      expect(calls).to eq(
        [
          :transaction_begin,
          [:assign_attributes, { name: "new" }],
          [:where, { id: ["10"] }],
          :destroy_all,
          :reset_attachments,
          :reset_blobs,
          [:attach, ["file"]],
          :save,
          :transaction_commit
        ]
      )
      expect(transaction_options).to eq([{ requires_new: true }])
    end

    it "削除のチェックだけで新しい画像が無いときは、添付を削除し、attach は呼ばない" do
      resource = build_resource(klass, save_result: true)
      setup_attachments(resource)

      host.save(resource, attributes: {}, images: { picture: { uploads: nil, purge_ids: ["10"] } })

      expect(calls).to eq(
        [
          :transaction_begin,
          [:assign_attributes, {}],
          [:where, { id: ["10"] }],
          :destroy_all,
          :reset_attachments,
          :reset_blobs,
          :save,
          :transaction_commit
        ]
      )
    end

    it "削除のチェックも新しい画像も無いときは、添付に触れない" do
      resource = build_resource(klass, save_result: true)
      setup_attachments(resource)

      host.save(resource, attributes: {}, images: { picture: { uploads: nil, purge_ids: nil } })

      expect(calls).to eq([:transaction_begin, [:assign_attributes, {}], :save, :transaction_commit])
    end

    it "保存が失敗すると、取り消してから、読み直したレコードに入力した値とエラーを戻して返す" do
      errors = double("errors")
      resource = build_resource(klass, save_result: false, errors: errors)
      setup_attachments(resource)
      reloaded_errors = double("reloaded errors")
      reloaded = double("reloaded", errors: reloaded_errors)
      allow(reloaded).to receive(:assign_attributes) { |attributes| calls << [:reloaded_assign_attributes, attributes] }
      allow(reloaded_errors).to receive(:merge!) { |merged| calls << [:merge_errors, merged] }

      result = host.save(
        resource,
        attributes: { name: "new" },
        images: { picture: { uploads: ["file"], purge_ids: ["10"] } },
        reload: lambda {
          calls << :reload
          reloaded
        }
      )

      expect(result).to eq([false, reloaded])
      expect(calls.drop_while { |call| call != :save }).to eq(
        [
          :save,
          :transaction_rollback,
          :transaction_begin,
          :reload,
          [:reloaded_assign_attributes, { name: "new" }],
          :transaction_rollback,
          [:merge_errors, errors]
        ]
      )
      expect(transaction_options).to eq([{ requires_new: true }, { requires_new: true }])
    end

    it "reload を省略すると、resource.class.find で読み直す" do
      resource = build_resource(klass, save_result: false)
      allow(resource).to receive(:id).and_return(5)
      setup_attachments(resource)
      reloaded = double("reloaded", assign_attributes: nil, errors: double("reloaded errors", merge!: nil))
      expect(klass).to receive(:find).with(5).and_return(reloaded)

      result = host.save(resource, attributes: {}, images: { picture: {} })

      expect(result).to eq([false, reloaded])
    end
  end

  describe "1 枚(has_one_attached)" do
    let(:klass) { resource_class(:has_one_attached) }
    let(:attachment) { double("attachment", id: 20) }
    let(:attached) { double("attached one", attachment: attachment) }
    let(:association) { double("thumbnail_attachment association") }

    def setup_attachment(resource)
      allow(resource).to receive(:thumbnail).and_return(attached)
      allow(resource).to receive(:association).with(:thumbnail_attachment).and_return(association)
      allow(attachment).to receive(:destroy) { calls << :destroy }
      allow(association).to receive(:reset) { calls << :reset_attachment }
      allow(attached).to receive(:attach) { |upload| calls << [:attach, upload] }
    end

    it "新しい画像が無く、チェックした ID が今の画像と一致すると、保存の前に添付を destroy し、purge は呼ばない" do
      resource = build_resource(klass, save_result: true)
      setup_attachment(resource)
      expect(attached).not_to receive(:purge)
      expect(attachment).not_to receive(:purge)

      host.save(resource, attributes: {}, images: { thumbnail: { uploads: nil, purge_ids: ["20"] } })

      expect(calls).to eq(
        [:transaction_begin, [:assign_attributes, {}], :destroy, :reset_attachment, :save, :transaction_commit]
      )
    end

    it "チェックした ID が今の画像と一致しないときは、削除しない" do
      resource = build_resource(klass, save_result: true)
      setup_attachment(resource)

      host.save(resource, attributes: {}, images: { thumbnail: { uploads: nil, purge_ids: ["21"] } })

      expect(calls).not_to include(:destroy)
    end

    it "今の画像が無いときは、削除のチェックがあっても何もせずに保存する" do
      resource = build_resource(klass, save_result: true)
      allow(resource).to receive(:thumbnail).and_return(double("attached one", attachment: nil))

      host.save(resource, attributes: {}, images: { thumbnail: { uploads: nil, purge_ids: ["20"] } })

      expect(calls).to eq([:transaction_begin, [:assign_attributes, {}], :save, :transaction_commit])
    end

    it "新しい画像を選んだときは、削除のチェックがあっても削除せず、attach で置き換える" do
      resource = build_resource(klass, save_result: true)
      setup_attachment(resource)

      host.save(resource, attributes: {}, images: { thumbnail: { uploads: "file", purge_ids: ["20"] } })

      expect(calls).to eq(
        [:transaction_begin, [:assign_attributes, {}], [:attach, "file"], :save, :transaction_commit]
      )
    end

    it "保存が失敗すると、削除も取り消される" do
      resource = build_resource(klass, save_result: false)
      setup_attachment(resource)
      reloaded = double("reloaded", assign_attributes: nil, errors: double("reloaded errors", merge!: nil))

      result = host.save(
        resource,
        attributes: {},
        images: { thumbnail: { uploads: nil, purge_ids: ["20"] } },
        reload: -> { reloaded }
      )

      expect(result).to eq([false, reloaded])
      expect(calls.first(6)).to eq(
        [:transaction_begin, [:assign_attributes, {}], :destroy, :reset_attachment, :save, :transaction_rollback]
      )
    end
  end
end
