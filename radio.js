const button = document.querySelector('.radio__button');
const audio = document.querySelector('.radio audio');
const connectionTimeout = 15000;

let currentAttempt;

function showState(state) {
  button.dataset.state = state;
  button.setAttribute('aria-label', {
    idle: 'Включить радио',
    connecting: 'Отменить подключение к радио',
    playing: 'Остановить радио',
  }[state]);
}

function stop() {
  clearTimeout(currentAttempt?.timer);
  currentAttempt = undefined;
  audio.pause();
  audio.removeAttribute('src');
  audio.load();
  showState('idle');
}

function connectionFailed(attempt) {
  if (currentAttempt === attempt) {
    stop();
  }
}

function waitForStream(attempt) {
  clearTimeout(attempt.timer);
  showState('connecting');
  attempt.timer = setTimeout(() => connectionFailed(attempt), connectionTimeout);
}

button.addEventListener('click', () => {
  if (currentAttempt) {
    stop();
    return;
  }

  const attempt = {};
  currentAttempt = attempt;
  waitForStream(attempt);
  audio.src = audio.dataset.stream;
  audio.play().catch(() => connectionFailed(attempt));
});

audio.addEventListener('playing', () => {
  if (currentAttempt && !audio.paused) {
    clearTimeout(currentAttempt.timer);
    showState('playing');
  }
});

audio.addEventListener('waiting', () => {
  if (currentAttempt && button.dataset.state === 'playing') {
    waitForStream(currentAttempt);
  }
});

audio.addEventListener('error', () => {
  if (currentAttempt && audio.error) connectionFailed(currentAttempt);
});

audio.addEventListener('pause', () => {
  if (currentAttempt && audio.paused && !audio.error && !audio.ended) stop();
});

audio.addEventListener('ended', () => {
  if (currentAttempt && audio.ended) connectionFailed(currentAttempt);
});
