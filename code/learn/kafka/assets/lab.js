// Copy buttons on the commands, and the quiz: data-answer is the index of the correct button.
document.querySelectorAll(".cmd").forEach((block) => {
  const button = document.createElement("button");
  button.type = "button";
  button.textContent = "Copy";
  button.addEventListener("click", async () => {
    const code = block.querySelector("code");
    try {
      await navigator.clipboard.writeText(code.textContent);
      button.textContent = "Copied";
    } catch {
      getSelection().selectAllChildren(code);
      button.textContent = "Selected";
    }
    setTimeout(() => (button.textContent = "Copy"), 1500);
  });
  block.append(button);
});

document.querySelectorAll(".quiz").forEach((quiz) => {
  const answer = Number(quiz.dataset.answer);
  const buttons = quiz.querySelectorAll("button");
  buttons.forEach((button, index) => {
    button.addEventListener("click", () => {
      buttons.forEach((b) => (b.disabled = true));
      buttons[answer].classList.add("right");
      if (index !== answer) button.classList.add("wrong");
      quiz.classList.add(index === answer ? "passed" : "failed");
      quiz.querySelector(".why").hidden = false;
    });
  });
});
