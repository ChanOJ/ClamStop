// The only script of the site. Loaded in <head> without defer, so that the language is settled
// before the page shows.
//
// - Language: the English pages are the default address. They lead to the language chosen last
//   in the drop-down (kept in local storage, in the browser only), else to the first language of
//   the browser that the site has. The other addresses are shown as asked.
// - The language drop-down closes on a click elsewhere and on Escape.
// - The titles of the home page show in turn, unless less motion is asked for; they stop under
//   the pointer and with their button.
// - Email addresses are not written in the HTML, to limit scraping: their parts are stored
//   reversed in data attributes and assembled here.
(function () {
  'use strict';

  var KEY = 'language';
  // The root of the site, where this script is.
  var root = new URL('.', document.currentScript.src);

  // The site's code for a language of the browser, or null. Chinese: Simplified only.
  function supported(tag, codes) {
    var parts = String(tag).toLowerCase().split('-');
    if (parts[0] === 'zh') {
      var traditional = parts.indexOf('hant') > 0 ||
        (parts.indexOf('hans') < 0 && /-(tw|hk|mo)\b/.test(String(tag).toLowerCase()));
      return traditional ? null : 'zh-Hans';
    }
    return codes.indexOf(parts[0]) < 0 ? null : parts[0];
  }

  function preferred(saved, browser, codes) {
    if (codes.indexOf(saved) >= 0) return saved;
    for (var i = 0; i < browser.length; i++) {
      var code = supported(browser[i], codes);
      if (code) return code;
    }
    return null;
  }

  function redirect() {
    var page = document.documentElement;
    // Only the pages of the default language lead elsewhere.
    if (page.lang !== 'en') return;
    var saved;
    try {
      saved = window.localStorage.getItem(KEY);
    } catch (error) {
      return; // Without storage, choosing English could not be remembered: stay here.
    }
    // The languages of the page, from its <link> elements, which come before this script.
    var codes = Array.prototype.map.call(
      document.querySelectorAll('link[rel="alternate"][hreflang]:not([hreflang="x-default"])'),
      function (link) { return link.hreflang; });
    var code = preferred(saved, navigator.languages || [navigator.language], codes);
    if (code && code !== 'en') {
      // The same page below the folder of the language: "", "help/" or "privacy/".
      var path = window.location.pathname.slice(root.pathname.length);
      window.location.replace(root.pathname + code + '/' + path +
        window.location.search + window.location.hash);
    }
  }

  function menu() {
    return document.querySelector('.languages details[open]');
  }

  document.addEventListener('click', function (event) {
    var link = event.target.closest('.languages a[hreflang]');
    if (link) {
      try {
        window.localStorage.setItem(KEY, link.hreflang);
      } catch (error) {
        // Not remembered.
      }
    }
    var open = menu();
    if (open && !open.contains(event.target)) open.open = false;
  });

  document.addEventListener('keydown', function (event) {
    var open = menu();
    if (event.key !== 'Escape' || !open) return;
    var focused = open.contains(document.activeElement);
    open.open = false;
    if (focused) open.querySelector('summary').focus();
  });

  function rotateTitles() {
    var rotator = document.querySelector('.rotator');
    if (!rotator) return;
    var area = rotator.querySelector('.titles');
    var titles = area.querySelectorAll('.title');
    var button = rotator.querySelector('button');
    var less = window.matchMedia('(prefers-reduced-motion: reduce)');
    var shown = 0;
    var paused = false;
    var hovered = false;
    var timer;

    function show(index) {
      titles[shown].classList.remove('current');
      shown = index;
      titles[shown].classList.add('current');
    }

    // Each title gets its whole time, also after a pause.
    function schedule() {
      window.clearTimeout(timer);
      if (paused || hovered || less.matches) return;
      timer = window.setTimeout(function () {
        show((shown + 1) % titles.length);
        schedule();
      }, 4000);
    }

    function motionChanged() {
      button.hidden = less.matches;
      if (less.matches) show(0);
      schedule();
    }

    button.addEventListener('click', function () {
      paused = !paused;
      var label = paused ? button.dataset.play : button.dataset.pause;
      button.classList.toggle('paused', paused);
      button.setAttribute('aria-label', label);
      button.title = label;
      schedule();
    });
    // A finger has no hover: only a mouse or a pen stops the titles this way.
    ['pointerenter', 'pointerleave'].forEach(function (type) {
      area.addEventListener(type, function (event) {
        if (event.pointerType === 'touch') return;
        hovered = type === 'pointerenter';
        schedule();
      });
    });
    less.addEventListener('change', motionChanged);
    motionChanged();
  }

  document.addEventListener('DOMContentLoaded', function () {
    rotateTitles();

    function reverse(text) {
      return text.split('').reverse().join('');
    }
    // Without scripts, the spelled-out form stays.
    document.querySelectorAll('span.mail').forEach(function (element) {
      var link = document.createElement('a');
      link.textContent = reverse(element.dataset.user) + '@' + reverse(element.dataset.domain);
      link.href = 'mailto:' + link.textContent;
      element.replaceChildren(link);
    });
  });

  redirect();
})();
