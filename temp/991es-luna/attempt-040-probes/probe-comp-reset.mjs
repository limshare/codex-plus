import { createCasioReference } from '../../../components/calculator/engine/reference/casio-reference.mjs';
import { decode991Frame } from '../../../components/calculator/engine/reference/decode-991-lcd.mjs';

const sequences = [
  { id: 'clr-menu', keys: [['SHIFT', 7], ['9', 15]] },
  { id: 'clr-choice-3', keys: [['SHIFT', 7], ['9', 15], ['3', 2]] },
  { id: 'clr-confirm', keys: [['SHIFT', 7], ['9', 15], ['3', 2], ['=', 96]] },
];
for (const sequence of sequences) {
  for (let run = 0; run < 2; run++) {
    const ref = await createCasioReference('991', { hostHandshake: true });
    try {
      const out = [];
      for (const [label, code] of sequence.keys) {
        const r = ref.press(code, { holdMs: 200, sampleEveryMs: 50, settleMs: 650 });
        const decoded = decode991Frame(r.settled.bytes);
        out.push({ label, code, hash: r.settled.sha256, screenKind: decoded.screenKind, inputText: decoded.inputText, resultText: decoded.resultText, indicators: decoded.indicators });
      }
      console.log(JSON.stringify({ id: sequence.id, run, out }));
    } finally { ref.dispose(); }
  }
}
