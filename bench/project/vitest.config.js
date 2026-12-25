import { quickpickle } from 'quickpickle'

export default {
  plugins: [quickpickle()],
  resolve: {
    // quickpickle 在 jsdom 環境下會載入 pngjs/browser（套件沒宣告 exports，少了副檔名）
    alias: { 'pngjs/browser': 'pngjs/browser.js' },
  },
  test: {
    include: ['features/**/*.feature', 'tests/**/*.test.js'],
    setupFiles: ['features/steps/order.steps.js'],
    server: { deps: { inline: ['quickpickle'] } },
  },
}
