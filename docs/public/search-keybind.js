/* Sonder search: Ctrl+Shift+S or Cmd+Shift+S only (extra binding). */
(function () {
	function openSearch() {
		var btn =
			document.querySelector("button[data-open-modal]") ||
			document.querySelector("site-search button") ||
			document.querySelector('button[aria-label*="Search"]') ||
			document.querySelector('button[aria-label*="search"]');
		if (btn) btn.click();
	}
	window.addEventListener(
		"keydown",
		function (e) {
			var key = e.key;
			if (
				(e.ctrlKey || e.metaKey) &&
				e.shiftKey &&
				!e.altKey &&
				(key === "S" || key === "s")
			) {
				e.preventDefault();
				openSearch();
			}
		},
		true
	);
})();
