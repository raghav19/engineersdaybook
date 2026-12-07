// Quiz component: a .quiz block holds buttons and a hidden .why. data-answer is the index of the correct button.
const quizzes = document.querySelectorAll(".quiz");
const score = document.querySelector(".score");

function showScore() {
  if (!score) return;
  const done = document.querySelectorAll(".quiz.passed, .quiz.failed").length;
  const right = document.querySelectorAll(".quiz.passed").length;
  score.textContent = `${right} of ${done} answered correctly. ${quizzes.length - done} to go.`;
}

quizzes.forEach((quiz) => {
  const answer = Number(quiz.dataset.answer);
  const buttons = quiz.querySelectorAll("button");
  buttons.forEach((button, index) => {
    button.addEventListener("click", () => {
      buttons.forEach((b, i) => {
        b.disabled = true;
        if (i === answer) b.classList.add("right");
      });
      if (index !== answer) button.classList.add("wrong");
      quiz.classList.add(index === answer ? "passed" : "failed");
      quiz.querySelector(".why").hidden = false;
      showScore();
    });
  });
});
showScore();
