/* GSS Kugiji: show a clear loading screen before opening internal pages */
(function () {
  if (window.__gssLoadingNavigationReady) return;
  window.__gssLoadingNavigationReady = true;

  function showLoading() {
    if (document.getElementById("gss-page-loading")) return;
    var overlay = document.createElement("div");
    overlay.id = "gss-page-loading";
    overlay.setAttribute("role", "status");
    overlay.setAttribute("aria-live", "polite");
    overlay.innerHTML = '<div class="gss-loading-panel"><span class="gss-loading-spinner"></span><strong>Loading...</strong><small>Please wait while the page opens.</small></div>';
    document.body.appendChild(overlay);
  }

  var style = document.createElement("style");
  style.textContent = `
    #gss-page-loading {
      position: fixed; inset: 0; z-index: 999999;
      display: flex; align-items: center; justify-content: center;
      background: rgba(7, 25, 48, .72); backdrop-filter: blur(3px);
      padding: 20px;
    }
    #gss-page-loading .gss-loading-panel {
      min-width: 190px; padding: 24px 28px; border-radius: 16px;
      background: #fff; color: #123b72; text-align: center;
      box-shadow: 0 15px 50px rgba(0,0,0,.25);
      display: flex; flex-direction: column; align-items: center; gap: 10px;
      font-family: Arial, sans-serif;
    }
    #gss-page-loading .gss-loading-spinner {
      width: 34px; height: 34px; border: 4px solid #dce8f2;
      border-top-color: #087b45; border-radius: 50%;
      animation: gssPageSpin .75s linear infinite;
    }
    #gss-page-loading strong { font-size: 17px; }
    #gss-page-loading small { font-size: 12px; color: #526477; }
    @keyframes gssPageSpin { to { transform: rotate(360deg); } }
  `;
  document.head.appendChild(style);

  document.addEventListener("click", function (event) {
    if (event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    var link = event.target.closest && event.target.closest("a[href]");
    if (!link || link.hasAttribute("download") || (link.target && link.target !== "_self")) return;
    var href = link.getAttribute("href");
    if (!href || href.charAt(0) === "#" || /^(mailto:|tel:|javascript:)/i.test(href)) return;
    var destination;
    try { destination = new URL(link.href, window.location.href); } catch (_) { return; }
    if (destination.origin !== window.location.origin) return;
    if (/\/admin\.html$/i.test(destination.pathname)) return;
    if (destination.pathname === window.location.pathname && destination.search === window.location.search && destination.hash) return;
    event.preventDefault();
    showLoading();
    window.setTimeout(function () { window.location.href = destination.href; }, 250);
  });
})();