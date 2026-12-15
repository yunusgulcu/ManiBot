const js = require("@eslint/js");
const globals = require("globals");
const prettier = require("eslint-config-prettier/flat");

module.exports = [
  { ignores: ["coverage/"] },
  js.configs.recommended,
  prettier,
  {
    languageOptions: {
      sourceType: "commonjs",
      globals: { ...globals.node, ...globals.jest },
    },
    rules: {
      "no-shadow": ["error", { allow: ["err", "resolve", "reject"] }],
      "no-var": "error",
      "prefer-const": "error",
    },
  },
];
