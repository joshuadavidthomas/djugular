# Server-side templates in Blood, as of 2026-12-23

An agent's search of GitHub and Blood's own packages, the day after Blood 0.0.19.

- **Blood's `http` package** has `HtmlBuf` and `SafeHtml`, for building escaped HTML in code. It has no template files.
- **[0xZKnw/blood-jinja](https://github.com/0xZKnw/blood-jinja/tree/f261de4a4a7e4fd7559504100fe82769b81683ec)**, made that day, MIT. Jinja's `if`, `for` and expressions, with JSON for the values. No filters, `include`, `extends`, `block` or HTML escaping.
- **[grierj/blood-html-template](https://github.com/grierj/blood-html-template)**, made that day. An empty repository, described as a "Context-aware Go-style HTML template engine in pure Blood".
- **[ChandlerBaskins/blood-clot](https://github.com/ChandlerBaskins/blood-clot/tree/afe99ef9a5b99b6fd0a185f69c77cab217bbb5c0)** compiles templates into the program, but for the browser.
