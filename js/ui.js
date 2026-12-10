/* Presentation only: observes the original rendered question counter. */
document.addEventListener('DOMContentLoaded', function () {
  const counter = document.getElementById('question-number');
  if (!counter || typeof questions === 'undefined') return;
  const progress = document.createElement('div');
  progress.className = 'cn-progress';
  progress.setAttribute('role', 'progressbar');
  progress.setAttribute('aria-label', '答题进度');
  progress.setAttribute('aria-valuemin', '0');
  progress.setAttribute('aria-valuemax', String(questions.length));
  const bar = document.createElement('div');
  progress.appendChild(bar);
  counter.insertAdjacentElement('afterend', progress);
  const refresh = () => {
    const match = counter.textContent.match(/第\s*(\d+)\s*题/);
    if (!match || !questions.length) return;
    const n = Math.min(questions.length, Math.max(0, Number(match[1]) - 1));
    progress.setAttribute('aria-valuenow', String(n));
    bar.style.width = (100 * n / questions.length) + '%';
  };
  new MutationObserver(refresh).observe(counter, {childList:true, characterData:true, subtree:true});
  refresh();
});
