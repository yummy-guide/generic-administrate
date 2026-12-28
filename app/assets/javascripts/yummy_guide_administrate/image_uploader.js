// 画像アップロード用の共通フィールド(ImageUploaderField)の動作。
//
// - 対象エリアのクリック・Enter・Space でファイル選択ダイアログを開く
// - 対象エリアへのドラッグ&ドロップでファイルを追加する
// - 追加で選択・ドロップしても前の選択を残すため、選択済みのファイル一覧を DataTransfer で組み直して input に戻す
// - 保存済みの画像(削除にチェックしたものを除く)と新しく選んだ画像の合計を data-max-uploads 以下に制限する
//   (data-max-uploads が無い場合は制限しない。1 枚の欄は、保存時に置き換わるため保存済みの画像を数えない)
// - 新しく選んだ画像の枚数を data-max-new-uploads 以下に制限する(data-max-new-uploads が無い場合は制限しない)
// - input の accept に合わないファイルは受け付けない(ダイアログだけでなくドロップでも判定する)
// - 選択したファイルをプレビューする
// - プレビューの取り消しボタンで、選択したファイルを1件ずつ外す
//
// フェーズ2(クロップ、1.5MB を超える画像の圧縮)は未実装。追加する場合は addFiles で
// 受け付けた File を差し替える。各サービスの既存の圧縮処理(picture_previews.js)は
// data-picture-input が付いた input だけを対象にしており、このフィールドの input には
// data-picture-input を付けていないため、置き換えた画面ではフェーズ2の実装まで圧縮されない。
(function() {
  var UPLOADER_SELECTOR = "[data-behavior='image-uploader']";

  function findUploader(element) {
    return element && element.closest ? element.closest(UPLOADER_SELECTOR) : null;
  }

  function findInput(uploader) {
    return uploader.querySelector("[data-role='image-uploader-input']");
  }

  function selectedFiles(uploader) {
    if (!uploader.imageUploaderFiles) {
      uploader.imageUploaderFiles = new DataTransfer();
    }

    return uploader.imageUploaderFiles;
  }

  // 属性が無い場合は null(制限なし)を返す
  function limitAttribute(uploader, name) {
    if (!uploader.hasAttribute(name)) return null;

    var value = parseInt(uploader.getAttribute(name), 10);
    return isNaN(value) || value < 1 ? 1 : value;
  }

  function maxUploads(uploader) {
    return limitAttribute(uploader, "data-max-uploads");
  }

  function maxNewUploads(uploader) {
    return limitAttribute(uploader, "data-max-new-uploads");
  }

  // 1 枚の欄は、新しい画像を選ぶと保存済みの画像と置き換わるため、保存済みの画像を数えない
  function activeSavedCount(uploader) {
    if (uploader.getAttribute("data-multiple") !== "true") return 0;

    var saved = uploader.querySelectorAll("[data-role='image-uploader-saved']");
    var purged = uploader.querySelectorAll("[data-role='image-uploader-purge']:checked");

    return saved.length - purged.length;
  }

  // 合計の上限までの残りの枚数。上限が無い場合は Infinity
  function remainingSlots(uploader) {
    var max = maxUploads(uploader);
    if (max === null) return Infinity;

    return max - activeSavedCount(uploader) - selectedFiles(uploader).files.length;
  }

  // 1 回に選べる枚数までの残りの枚数。制限が無い場合は Infinity
  function remainingNewSlots(uploader) {
    var max = maxNewUploads(uploader);
    if (max === null) return Infinity;

    return max - selectedFiles(uploader).files.length;
  }

  // accept の書式(MIME 型・"image/*" のようなワイルドカード・".png" のような拡張子)と照合する
  function isAcceptedFile(uploader, file) {
    var input = findInput(uploader);
    var accept = (input && input.getAttribute("accept")) || "image/*";
    var type = (file.type || "").toLowerCase();
    var name = (file.name || "").toLowerCase();

    return accept.split(",").some(function(token) {
      var rule = token.trim().toLowerCase();
      if (!rule) return false;
      if (rule.charAt(0) === ".") return name.length > rule.length && name.slice(-rule.length) === rule;
      if (rule.slice(-2) === "/*") return type.indexOf(rule.slice(0, -1)) === 0;

      return type === rule;
    });
  }

  function setMessage(uploader, message) {
    var element = uploader.querySelector("[data-role='image-uploader-message']");
    if (!element) return;

    element.textContent = message || "";
    uploader.classList.toggle("is-error", Boolean(message));
  }

  function renderPreviews(uploader) {
    var container = uploader.querySelector("[data-role='image-uploader-previews']");
    if (!container) return;

    Array.prototype.forEach.call(container.querySelectorAll("img"), function(image) {
      URL.revokeObjectURL(image.src);
    });
    container.innerHTML = "";

    Array.prototype.forEach.call(selectedFiles(uploader).files, function(file, index) {
      var item = document.createElement("div");
      item.className = "yummy-guide-administrate-image-uploader__item";
      item.setAttribute("data-role", "image-uploader-preview");

      var image = document.createElement("img");
      image.className = "yummy-guide-administrate-image-uploader__image";
      image.alt = file.name;
      image.src = URL.createObjectURL(file);

      var remove = document.createElement("button");
      remove.type = "button";
      remove.className = "yummy-guide-administrate-image-uploader__remove";
      remove.setAttribute("data-role", "image-uploader-remove");
      remove.setAttribute("data-index", String(index));
      remove.setAttribute("aria-label", file.name + " を取り消す");
      remove.textContent = "取り消し";

      item.appendChild(image);
      item.appendChild(remove);
      container.appendChild(item);
    });
  }

  function syncInput(uploader) {
    var input = findInput(uploader);
    if (input) input.files = selectedFiles(uploader).files;

    renderPreviews(uploader);
  }

  function addFiles(uploader, files) {
    var store = selectedFiles(uploader);
    var message = "";

    Array.prototype.forEach.call(files, function(file) {
      if (!isAcceptedFile(uploader, file)) {
        message = "選択できない形式のファイルです";
        return;
      }

      if (remainingSlots(uploader) <= 0) {
        message = "画像は最大" + maxUploads(uploader) + "枚までです";
        return;
      }

      if (remainingNewSlots(uploader) <= 0) {
        message = "1回に選べるのは" + maxNewUploads(uploader) + "枚までです";
        return;
      }

      store.items.add(file);
    });

    setMessage(uploader, message);
    syncInput(uploader);
  }

  function removeFile(uploader, index, keepFocus) {
    var rest = new DataTransfer();
    Array.prototype.forEach.call(selectedFiles(uploader).files, function(file, i) {
      if (i !== index) rest.items.add(file);
    });

    uploader.imageUploaderFiles = rest;
    setMessage(uploader, "");
    syncInput(uploader);

    // プレビューを作り直すと押したボタンが無くなるため、キーボード操作では近くのボタンへフォーカスを移す
    if (!keepFocus) return;
    var buttons = uploader.querySelectorAll("[data-role='image-uploader-remove']");
    var next = buttons[index] || buttons[index - 1] || uploader.querySelector("[data-role='image-uploader-dropzone']");
    if (next) next.focus();
  }

  function openFileDialog(uploader) {
    var input = findInput(uploader);
    if (input) input.click();
  }

  // マウスで取り消すとプレビューが消えて欄が縮み、ダブルクリックの2回目が下の要素(送信ボタン等)に当たる。
  // 取り消しの直後に続くダブルクリックの2回目以降のクリックは無視し、次の1回のクリックで解除する
  // (送信ボタン等が押されないようにする。マウスの押し下げは止めないため、下の入力欄にフォーカスが移ることはある)
  function ignoreFollowingDoubleClick(event) {
    if (event.detail > 1) {
      event.preventDefault();
      event.stopPropagation();
      return;
    }

    document.removeEventListener("click", ignoreFollowingDoubleClick, true);
  }

  document.addEventListener("click", function(event) {
    var remove = event.target.closest("[data-role='image-uploader-remove']");
    if (remove) {
      // ダブルクリックの2回目は、作り直した後の別のボタンに当たることがあるため無視する
      if (event.detail > 1) return;

      var removeUploader = findUploader(remove);
      // event.detail が 0 の click は、キーボード(Enter / Space)で押されたもの
      if (!removeUploader) return;

      removeFile(removeUploader, parseInt(remove.getAttribute("data-index"), 10), event.detail === 0);
      if (event.detail === 1) document.addEventListener("click", ignoreFollowingDoubleClick, true);
      return;
    }

    var dropzone = event.target.closest("[data-role='image-uploader-dropzone']");
    if (!dropzone) return;
    // input.click() で発生した click が dropzone に伝わった場合は、再度開かない
    if (event.target.matches("[data-role='image-uploader-input']")) return;

    var uploader = findUploader(dropzone);
    if (uploader) openFileDialog(uploader);
  });

  document.addEventListener("keydown", function(event) {
    if (event.key !== "Enter" && event.key !== " ") return;

    var dropzone = event.target.closest("[data-role='image-uploader-dropzone']");
    if (!dropzone || event.target !== dropzone) return;

    event.preventDefault();
    var uploader = findUploader(dropzone);
    if (uploader) openFileDialog(uploader);
  });

  document.addEventListener("change", function(event) {
    var target = event.target;
    var uploader = findUploader(target);
    if (!uploader) return;

    if (target.matches("[data-role='image-uploader-input']")) {
      // ダイアログで選んだファイルで input の中身が置き換わるため、選択済みのファイルに追加し直す
      var picked = Array.prototype.slice.call(target.files);
      syncInput(uploader);
      addFiles(uploader, picked);
      return;
    }

    if (target.matches("[data-role='image-uploader-purge']")) {
      // 新しく選んだ画像があり、削除のチェックを外すと上限を超える場合は、チェックを戻す。
      // 新しく選んだ画像が無い場合は戻さない(保存済みの画像がすでに上限を超えているレコードで、チェックを外せなくなるため)
      if (!target.checked && selectedFiles(uploader).files.length > 0 && remainingSlots(uploader) < 0) {
        target.checked = true;
        setMessage(uploader, "画像が最大" + maxUploads(uploader) + "枚を超えるため、削除を取り消せません");
        return;
      }

      setMessage(uploader, "");
    }
  });

  ["dragenter", "dragover"].forEach(function(name) {
    document.addEventListener(name, function(event) {
      var dropzone = event.target.closest && event.target.closest("[data-role='image-uploader-dropzone']");
      if (!dropzone) return;

      event.preventDefault();
      dropzone.classList.add("is-dragover");
    });
  });

  document.addEventListener("dragleave", function(event) {
    var dropzone = event.target.closest && event.target.closest("[data-role='image-uploader-dropzone']");
    if (!dropzone || dropzone.contains(event.relatedTarget)) return;

    dropzone.classList.remove("is-dragover");
  });

  document.addEventListener("drop", function(event) {
    var dropzone = event.target.closest && event.target.closest("[data-role='image-uploader-dropzone']");
    if (!dropzone) return;

    event.preventDefault();
    dropzone.classList.remove("is-dragover");

    var uploader = findUploader(dropzone);
    if (uploader && event.dataTransfer) addFiles(uploader, event.dataTransfer.files);
  });
})();
