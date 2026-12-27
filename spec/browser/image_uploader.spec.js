// ImageUploaderField のドラッグ&ドロップ・選択ダイアログ・プレビュー・上限を、実際の form partial を描画した HTML で確認する。
// HTML は `bundle exec rake browser:fixtures` で tmp/browser_fixtures に出力する。
// OS のファイル選択ダイアログの表示と、デスクトップからの実際のドラッグは対象外。
const fs = require("fs");
const path = require("path");
const { test, expect } = require("@playwright/test");

const ROOT = path.resolve(__dirname, "../..");
const FIXTURE_DIR = path.join(ROOT, "tmp/browser_fixtures");
const SCRIPT_PATH = path.join(ROOT, "app/assets/javascripts/yummy_guide_administrate/image_uploader.js");
const PNG = Buffer.from(
  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==",
  "base64"
);

function png(name) {
  return { name: name, mimeType: "image/png", buffer: PNG };
}

const dropzone = (page) => page.locator("[data-role='image-uploader-dropzone']");
const input = (page) => page.locator("[data-role='image-uploader-input']");
const message = (page) => page.locator("[data-role='image-uploader-message']");
const previews = (page) => page.locator("[data-role='image-uploader-preview'] img");

async function open(page, fixture) {
  const file = path.join(FIXTURE_DIR, fixture + ".html");
  if (!fs.existsSync(file)) {
    throw new Error(file + " がありません。先に `bundle exec rake browser:fixtures` を実行してください");
  }

  await page.route("http://fixture.test/" + fixture, (route) =>
    route.fulfill({ contentType: "text/html; charset=utf-8", body: fs.readFileSync(file) })
  );
  await page.goto("/" + fixture);
  await page.addScriptTag({ path: SCRIPT_PATH });
}

// 画像欄のすぐ下にあるフォームの送信ボタンを大きくし、欄が縮んだときにカーソルの下に来るようにする。
// フォームが送信された回数を window.submitCount で数える(ページは移動させない)
async function watchSubmitBelow(page) {
  await page.evaluate(() => {
    var button = document.querySelector("form button[type='submit']");
    button.style.display = "block";
    button.style.width = "100%";
    button.style.height = "200px";
    window.submitCount = 0;
    window.submitButtonClicks = [];
    // ダブルクリックの2回目が送信ボタンに当たったかを確かめるため、ボタンに当たったクリックが、続けて押したクリックの何回目か(event.detail)を記録する。
    // 取り消しに続くダブルクリックの2回目以降は document の capture で止めるため、その前に動く window の capture で記録する
    window.addEventListener("click", function(event) {
      if (button.contains(event.target)) window.submitButtonClicks.push(event.detail);
    }, true);
    button.form.addEventListener("submit", function(event) {
      event.preventDefault();
      window.submitCount += 1;
    });
  });
}

async function chooseFiles(page, files) {
  const chooser = page.waitForEvent("filechooser");
  await dropzone(page).click();
  await (await chooser).setFiles(files);
}

async function inputFileNames(page) {
  return input(page).evaluate((element) => Array.from(element.files).map((file) => file.name));
}

async function expectPreviewsLoaded(page, count) {
  await expect(previews(page)).toHaveCount(count);
  for (const image of await previews(page).all()) {
    await expect.poll(() => image.evaluate((element) => element.complete && element.naturalWidth)).toBeGreaterThan(0);
  }
}

// multipart の各パートの name と filename を取り出す
function multipartParts(request) {
  const boundary = request.headers()["content-type"].match(/boundary=(.+)$/)[1];
  return request
    .postDataBuffer()
    .toString("latin1")
    .split("--" + boundary)
    .map((part) => part.match(/name="([^"]*)"(?:; filename="([^"]*)")?/))
    .filter(Boolean)
    .map((match) => ({ name: match[1], filename: match[2] }));
}

test.describe("複数枚(上限3枚)", () => {
  test("ドロップした画像がプレビューされ、input に入る", async ({ page }) => {
    await open(page, "image_uploader_multiple");

    await dropzone(page).drop({ files: [png("a.png"), png("b.png")] });

    await expectPreviewsLoaded(page, 2);
    expect(await inputFileNames(page)).toEqual(["a.png", "b.png"]);
  });

  test("ドラッグ中は is-dragover が付き、離れると外れる", async ({ page }) => {
    await open(page, "image_uploader_multiple");

    await dropzone(page).dispatchEvent("dragover");
    await expect(dropzone(page)).toHaveClass(/is-dragover/);
    await dropzone(page).dispatchEvent("dragleave");
    await expect(dropzone(page)).not.toHaveClass(/is-dragover/);
  });

  test("クリックで選択ダイアログが開き、2回目の選択は1回目に追加される", async ({ page }) => {
    await open(page, "image_uploader_multiple");

    await chooseFiles(page, [png("a.png")]);
    await chooseFiles(page, [png("b.png")]);
    await dropzone(page).drop({ files: [png("c.png")] });

    await expectPreviewsLoaded(page, 3);
    expect(await inputFileNames(page)).toEqual(["a.png", "b.png", "c.png"]);
  });

  test("Enter キーで選択ダイアログが開く", async ({ page }) => {
    await open(page, "image_uploader_multiple");

    const chooser = page.waitForEvent("filechooser");
    await dropzone(page).focus();
    await page.keyboard.press("Enter");
    await (await chooser).setFiles([png("a.png")]);

    expect(await inputFileNames(page)).toEqual(["a.png"]);
  });

  test("上限を超えた画像は受け付けず、メッセージを表示する", async ({ page }) => {
    await open(page, "image_uploader_multiple");

    await dropzone(page).drop({ files: [png("a.png"), png("b.png"), png("c.png"), png("d.png")] });

    expect(await inputFileNames(page)).toEqual(["a.png", "b.png", "c.png"]);
    await expect(message(page)).toHaveText("画像は最大3枚までです");
  });

  test("画像以外のファイルは受け付けない", async ({ page }) => {
    await open(page, "image_uploader_multiple");

    await dropzone(page).drop({ files: [{ name: "a.txt", mimeType: "text/plain", buffer: Buffer.from("text") }] });

    expect(await inputFileNames(page)).toEqual([]);
    await expect(message(page)).toHaveText("選択できない形式のファイルです");
  });

  test("取り消すと、その画像だけが外れ、送信されない", async ({ page }) => {
    await open(page, "image_uploader_multiple");
    await dropzone(page).drop({ files: [png("a.png"), png("b.png"), png("c.png")] });

    await page.getByRole("button", { name: "b.png を取り消す" }).click();

    await expectPreviewsLoaded(page, 2);
    expect(await inputFileNames(page)).toEqual(["a.png", "c.png"]);

    let parts;
    await page.route("http://fixture.test/submit", (route) => {
      parts = multipartParts(route.request());
      route.fulfill({ body: "ok" });
    });
    await page.getByRole("button", { name: "Submit" }).click();
    await expect.poll(() => parts).toBeDefined();

    const files = parts.filter((part) => part.name === "area[pictures][]" && part.filename);
    expect(files.map((part) => part.filename)).toEqual(["a.png", "c.png"]);
  });

  test("上限まで選んだ後に取り消すと、もう1枚追加できる", async ({ page }) => {
    await open(page, "image_uploader_multiple");
    await dropzone(page).drop({ files: [png("a.png"), png("b.png"), png("c.png"), png("d.png")] });
    await expect(message(page)).toHaveText("画像は最大3枚までです");

    await page.getByRole("button", { name: "a.png を取り消す" }).click();
    await expect(message(page)).toHaveText("");
    await dropzone(page).drop({ files: [png("d.png")] });

    expect(await inputFileNames(page)).toEqual(["b.png", "c.png", "d.png"]);
  });

  test("取り消しボタンを押しても送信しない", async ({ page }) => {
    await open(page, "image_uploader_multiple");
    await dropzone(page).drop({ files: [png("a.png")] });
    await expect(page.getByRole("button", { name: "a.png を取り消す" })).toHaveAttribute("type", "button");

    let submitted = false;
    let chooserOpened = false;
    await page.route("http://fixture.test/submit", (route) => {
      submitted = true;
      route.fulfill({ body: "ok" });
    });
    page.on("filechooser", () => {
      chooserOpened = true;
    });

    await page.getByRole("button", { name: "a.png を取り消す" }).click();
    await page.waitForTimeout(300);

    expect(submitted).toBe(false);
    expect(chooserOpened).toBe(false);
    expect(await inputFileNames(page)).toEqual([]);
  });

  test("取り消しをダブルクリックしても、外れるのはその画像だけ", async ({ page }) => {
    await open(page, "image_uploader_multiple");
    await dropzone(page).drop({ files: [png("a.png"), png("b.png"), png("c.png")] });
    await expectPreviewsLoaded(page, 3);

    await page.getByRole("button", { name: "a.png を取り消す" }).dblclick();

    await expectPreviewsLoaded(page, 2);
    expect(await inputFileNames(page)).toEqual(["b.png", "c.png"]);
  });

  test("キーボードで取り消すと、次の取り消しボタンにフォーカスが移る", async ({ page }) => {
    await open(page, "image_uploader_multiple");
    await dropzone(page).drop({ files: [png("a.png"), png("b.png")] });

    await page.getByRole("button", { name: "a.png を取り消す" }).focus();
    await page.keyboard.press("Enter");
    await expect(page.getByRole("button", { name: "b.png を取り消す" })).toBeFocused();

    await page.keyboard.press("Enter");
    await expect(dropzone(page)).toBeFocused();
    expect(await inputFileNames(page)).toEqual([]);
  });

  test("最後の画像をキーボードで取り消すと、1つ前の取り消しボタンにフォーカスが移る", async ({ page }) => {
    await open(page, "image_uploader_multiple");
    await dropzone(page).drop({ files: [png("a.png"), png("b.png"), png("c.png")] });

    await page.getByRole("button", { name: "c.png を取り消す" }).focus();
    await page.keyboard.press("Enter");
    await expect(page.getByRole("button", { name: "b.png を取り消す" })).toBeFocused();

    await page.keyboard.press("Space");
    await expect(page.getByRole("button", { name: "a.png を取り消す" })).toBeFocused();
    expect(await inputFileNames(page)).toEqual(["a.png"]);
  });

  test("マウスで取り消したときは、次の取り消しボタンにフォーカスを移さない", async ({ page }) => {
    await open(page, "image_uploader_multiple");
    await dropzone(page).drop({ files: [png("a.png"), png("b.png")] });

    await page.getByRole("button", { name: "a.png を取り消す" }).click();

    await expect(page.getByRole("button", { name: "b.png を取り消す" })).not.toBeFocused();
  });

  test("1枚だけの取り消しをダブルクリックしても、下の送信ボタンで送信されない", async ({ page }) => {
    await open(page, "image_uploader_multiple");
    await watchSubmitBelow(page);
    await dropzone(page).drop({ files: [png("a.png")] });

    await page.getByRole("button", { name: "a.png を取り消す" }).dblclick();

    await expectPreviewsLoaded(page, 0);
    expect(await page.evaluate(() => window.submitCount)).toBe(0);
    expect(await page.evaluate(() => window.submitButtonClicks)).toEqual([2]);
  });

  test("取り消した後に、送信ボタンをダブルクリックすると2回とも送信される", async ({ page }) => {
    await open(page, "image_uploader_multiple");
    await watchSubmitBelow(page);
    await dropzone(page).drop({ files: [png("a.png")] });

    await page.getByRole("button", { name: "a.png を取り消す" }).click();
    await page.getByRole("button", { name: "Submit" }).dblclick();

    expect(await page.evaluate(() => window.submitCount)).toBe(2);
  });

  test("Space キーで選択ダイアログが開く", async ({ page }) => {
    await open(page, "image_uploader_multiple");

    const chooser = page.waitForEvent("filechooser");
    await dropzone(page).focus();
    await page.keyboard.press(" ");
    await (await chooser).setFiles([png("a.png")]);

    expect(await inputFileNames(page)).toEqual(["a.png"]);
  });

  test("ドロップした画像も accept と照合する", async ({ page }) => {
    await open(page, "image_uploader_png_only");

    await dropzone(page).drop({
      files: [
        { name: "a.jpg", mimeType: "image/jpeg", buffer: PNG },
        png("b.png"),
        { name: "c.webp", mimeType: "image/webp", buffer: PNG }
      ]
    });

    expect(await inputFileNames(page)).toEqual(["b.png", "c.webp"]);
    await expect(message(page)).toHaveText("選択できない形式のファイルです");
  });

  test("送信すると、選んだ画像がすべて送られる", async ({ page }) => {
    await open(page, "image_uploader_multiple");
    await dropzone(page).drop({ files: [png("a.png")] });
    await chooseFiles(page, [png("b.png")]);

    let parts;
    await page.route("http://fixture.test/submit", (route) => {
      parts = multipartParts(route.request());
      route.fulfill({ body: "ok" });
    });
    await page.getByRole("button", { name: "Submit" }).click();
    await expect.poll(() => parts).toBeDefined();

    const files = parts.filter((part) => part.name === "area[pictures][]" && part.filename);
    expect(files.map((part) => part.filename)).toEqual(["a.png", "b.png"]);
  });
});

test.describe("複数枚(合計の上限なし・1回に3枚)、保存済み6枚", () => {
  test("保存済みの画像の枚数に関わらず、1回に3枚まで選べる", async ({ page }) => {
    await open(page, "image_uploader_new_limit_saved_many");

    await dropzone(page).drop({ files: [png("a.png"), png("b.png"), png("c.png"), png("d.png")] });

    expect(await inputFileNames(page)).toEqual(["a.png", "b.png", "c.png"]);
    await expect(message(page)).toHaveText("1回に選べるのは3枚までです");
  });

  test("続けて選んだ画像も、1回に選べる枚数に数える", async ({ page }) => {
    await open(page, "image_uploader_new_limit_saved_many");

    await dropzone(page).drop({ files: [png("a.png"), png("b.png")] });
    await dropzone(page).drop({ files: [png("c.png"), png("d.png")] });

    expect(await inputFileNames(page)).toEqual(["a.png", "b.png", "c.png"]);
    await expect(message(page)).toHaveText("1回に選べるのは3枚までです");
  });

  test("3枚選んだ後に取り消すと、もう1枚追加できる", async ({ page }) => {
    await open(page, "image_uploader_new_limit_saved_many");
    await dropzone(page).drop({ files: [png("a.png"), png("b.png"), png("c.png")] });

    await page.getByRole("button", { name: "a.png を取り消す" }).click();
    await dropzone(page).drop({ files: [png("d.png")] });

    expect(await inputFileNames(page)).toEqual(["b.png", "c.png", "d.png"]);
  });

  test("3枚選んだ後でも、削除のチェックを外せる", async ({ page }) => {
    await open(page, "image_uploader_new_limit_saved_many");

    const purge = page.getByLabel("削除").first();
    await purge.check();
    await dropzone(page).drop({ files: [png("a.png"), png("b.png"), png("c.png")] });
    await purge.uncheck();

    await expect(purge).not.toBeChecked();
    await expect(message(page)).toHaveText("");
  });
});

test.describe("複数枚(上限3枚)、保存済み1枚", () => {
  test("保存済みの画像も上限に数える", async ({ page }) => {
    await open(page, "image_uploader_multiple_saved");

    await dropzone(page).drop({ files: [png("a.png"), png("b.png"), png("c.png")] });

    expect(await inputFileNames(page)).toEqual(["a.png", "b.png"]);
    await expect(message(page)).toHaveText("画像は最大3枚までです");
  });

  test("削除にチェックすると、1枚分追加できる", async ({ page }) => {
    await open(page, "image_uploader_multiple_saved");

    await page.getByLabel("削除").check();
    await dropzone(page).drop({ files: [png("a.png"), png("b.png"), png("c.png")] });

    expect(await inputFileNames(page)).toEqual(["a.png", "b.png", "c.png"]);
  });

  test("削除のチェックを外すと上限を超える場合は、チェックを戻す", async ({ page }) => {
    await open(page, "image_uploader_multiple_saved");

    const purge = page.getByLabel("削除");
    await purge.check();
    await dropzone(page).drop({ files: [png("a.png"), png("b.png"), png("c.png")] });
    await purge.click();

    await expect(purge).toBeChecked();
    await expect(message(page)).toHaveText("画像が最大3枚を超えるため、削除を取り消せません");
  });

  test("送信すると、削除にチェックした画像の ID が送られる", async ({ page }) => {
    await open(page, "image_uploader_multiple_saved");
    await page.getByLabel("削除").check();

    let parts;
    await page.route("http://fixture.test/submit", (route) => {
      parts = multipartParts(route.request());
      route.fulfill({ body: "ok" });
    });
    await page.getByRole("button", { name: "Submit" }).click();
    await expect.poll(() => parts).toBeDefined();

    expect(parts.filter((part) => part.name === "area[pictures_purge_ids][]")).toHaveLength(1);
  });
});

test.describe("複数枚(上限3枚)、保存済み4枚", () => {
  test("保存済みの画像が上限を超えている場合も、新しい画像を選ぶまでは削除のチェックを外せる", async ({ page }) => {
    await open(page, "image_uploader_multiple_saved_over_limit");

    const purge = page.getByLabel("削除").first();
    await purge.check();
    await purge.click();

    await expect(purge).not.toBeChecked();
    await expect(message(page)).toHaveText("");
  });
});

test.describe("1枚", () => {
  test("2枚目は受け付けない", async ({ page }) => {
    await open(page, "image_uploader_single");

    await dropzone(page).drop({ files: [png("a.png")] });
    await chooseFiles(page, [png("b.png")]);

    await expectPreviewsLoaded(page, 1);
    expect(await inputFileNames(page)).toEqual(["a.png"]);
    await expect(message(page)).toHaveText("画像は最大1枚までです");
  });

  test("取り消しをダブルクリックしても、下の送信ボタンで送信されない", async ({ page }) => {
    await open(page, "image_uploader_single");
    await watchSubmitBelow(page);
    await dropzone(page).drop({ files: [png("a.png")] });

    await page.getByRole("button", { name: "a.png を取り消す" }).dblclick();

    await expectPreviewsLoaded(page, 0);
    expect(await page.evaluate(() => window.submitCount)).toBe(0);
    expect(await page.evaluate(() => window.submitButtonClicks)).toEqual([2]);
  });

  test("選んだ画像を取り消すと、別の画像を選び直せる", async ({ page }) => {
    await open(page, "image_uploader_single");

    await dropzone(page).drop({ files: [png("a.png")] });
    await page.getByRole("button", { name: "a.png を取り消す" }).click();
    await chooseFiles(page, [png("b.png")]);

    await expectPreviewsLoaded(page, 1);
    expect(await inputFileNames(page)).toEqual(["b.png"]);
    await expect(message(page)).toHaveText("");
  });

  test("保存済みの画像がある場合も、削除にチェックせずに1枚選べ、2枚目は受け付けない", async ({ page }) => {
    await open(page, "image_uploader_single_saved");

    await dropzone(page).drop({ files: [png("a.png")] });
    expect(await inputFileNames(page)).toEqual(["a.png"]);
    await expect(message(page)).toHaveText("");

    await dropzone(page).drop({ files: [png("b.png")] });
    expect(await inputFileNames(page)).toEqual(["a.png"]);
    await expect(message(page)).toHaveText("画像は最大1枚までです");
  });
});
