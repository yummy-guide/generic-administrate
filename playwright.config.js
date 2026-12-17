// ブラウザで動かすテストの設定。実行前に `bundle exec rake browser:fixtures` で tmp/browser_fixtures を作る
const { defineConfig, devices } = require("@playwright/test");

module.exports = defineConfig({
  testDir: "spec/browser",
  testMatch: "**/*.spec.js",
  outputDir: "tmp/playwright/test-results",
  reporter: "list",
  use: {
    baseURL: "http://fixture.test"
  },
  projects: [
    { name: "chromium", use: { ...devices["Desktop Chrome"] } }
  ]
});
