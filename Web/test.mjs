// What the shared browser test (BBCGameKit/Web/test.mjs) needs to know about this game.
export default {
  // How far the cannon must have moved, in the game's units.
  stepRight: 60, mouseRight: 150, stickRight: 100,
  // Before the cannon is left to its fate: play, starting again if need be, until the score beats the lowest in the table.
  goodScore: `(() => { const g = webGame.game;
    for (let i = 0; i < 36000 && g.test_state(4) !== 2 && g.test_state(0) < 3000; i++) {
      if (g.test_state(4) === 0) { g.game_key(122, 1, 0); webGame.step(1 / 60); g.game_key(122, 0, 0); g.game_key(49, 1, 32); }
      if (i % 90 === 0) { g.game_key(i % 180 ? 123 : 124, 1, 0); g.game_key(i % 180 ? 124 : 123, 0, 0); g.game_key(49, 1, 32); }
      webGame.step(1 / 60);
    }
    for (const k of [49, 123, 124]) g.game_key(k, 0, 0); })()`,
  // Every frame of the forty minutes: the twin cannon, divers and tractor beams, and the wave cleared every 25 seconds.
  keepGoing: `if (g.test_state(4) === 1) {
    if (i % 1500 === 0) g.test_set(0, 0);
    if (i % 1500 === 700) g.test_set(1, 0);
    if (i % 1500 === 800) g.test_set(2, 4);
    if (i % 3000 === 1100) g.test_set(3, 0);
  }`,
};
