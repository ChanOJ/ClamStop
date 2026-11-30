// Email addresses are not written in the HTML, to limit scraping: their parts are stored
// reversed in data attributes and assembled here. Without scripts, the spelled-out form stays.
(function () {
  'use strict';

  function reverse(text) {
    return text.split('').reverse().join('');
  }

  document.querySelectorAll('span.mail').forEach(function (element) {
    var link = document.createElement('a');
    link.textContent = reverse(element.dataset.user) + '@' + reverse(element.dataset.domain);
    link.href = 'mailto:' + link.textContent;
    element.replaceChildren(link);
  });
})();
