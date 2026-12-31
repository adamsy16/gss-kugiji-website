(() => {
  const addSchoolLogo = () => {
    const logoPath = 'assets/gss-kugiji-badge.webp';
    if (document.querySelector('img.school-crest, .brand img[src*="gss-kugiji-badge"], header img[src*="gss-kugiji-badge"]')) return;

    const crest = document.querySelector('.crest, .brand-mark');
    const makeImage = () => {
      const img = document.createElement('img');
      img.src = logoPath;
      img.alt = 'Government Secondary School Kugiji official badge';
      img.className = 'gss-interface-logo';
      return img;
    };

    if (crest) {
      crest.replaceChildren(makeImage());
      crest.classList.add('gss-logo-holder');
    } else {
      const target = document.querySelector('.brand, header .inner, header .headin, header, .head, .topin, .top, main');
      if (!target) return;
      const img = makeImage();
      img.classList.add('gss-logo-standalone');
      if (target.matches('main')) {
        const row = document.createElement('div');
        row.className = 'gss-logo-row';
        row.appendChild(img);
        target.insertBefore(row, target.firstChild);
      } else {
        target.insertBefore(img, target.firstChild);
        if (getComputedStyle(target).display === 'block') {
          target.style.display = 'flex';
          target.style.alignItems = 'center';
          target.style.gap = '12px';
          target.style.flexWrap = 'wrap';
        }
      }
    }

    if (!document.getElementById('gss-interface-logo-style')) {
      const style = document.createElement('style');
      style.id = 'gss-interface-logo-style';
      style.textContent = '.gss-logo-holder{display:grid!important;place-items:center!important;overflow:hidden}.gss-interface-logo{display:block;width:100%;height:100%;max-width:100%;max-height:100%;object-fit:contain}.gss-logo-standalone{display:block;width:48px;height:48px;flex:0 0 48px;object-fit:contain}.gss-logo-row{display:flex;align-items:center;gap:12px;margin:0 0 16px}';
      document.head.appendChild(style);
    }
  };

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', addSchoolLogo, { once: true });
  else addSchoolLogo();
})();