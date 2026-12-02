// Quiz component. Markup: <div class="quiz" data-answer="b" data-why="..."><p>Question</p><button data-k="a">..</button>...<p class="fb"></p></div>
document.querySelectorAll('.quiz').forEach(q => {
  q.querySelectorAll('button').forEach(b => b.addEventListener('click', () => {
    const right = b.dataset.k === q.dataset.answer;
    q.querySelectorAll('button').forEach(x => x.classList.remove('ok', 'no'));
    b.classList.add(right ? 'ok' : 'no');
    q.querySelector('.fb').textContent = right ? 'Correct. ' + q.dataset.why : 'Not yet. Read the section again, then try another answer.';
  }));
});
