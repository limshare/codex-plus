function Get-CodexRtlSharedPayload {
    @'
(function () {
  const RTL_RE = /[\u0590-\u05FF\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]/g;
  const LTR_RE = /[A-Za-z\u00C0-\u024F]/g;
  const STRONG_RE = /[\u0590-\u05FF\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFFA-Za-z\u00C0-\u024F]/;

  // Keep the classifier useful for scripts outside the Hebrew/Arabic ranges
  // covered by the legacy regex. This is code-point based so astral scripts
  // such as Adlam are handled as one character rather than two UTF-16 units.
  const RTL_CODE_POINT_RANGES = [
    [0x0590, 0x05ff], [0x0600, 0x06ff], [0x0700, 0x074f], [0x0750, 0x077f],
    [0x0780, 0x07bf], [0x07c0, 0x07ff], [0x0800, 0x083f], [0x0840, 0x085f],
    [0x0860, 0x086f], [0x0870, 0x089f], [0x08a0, 0x08ff], [0xfb1d, 0xfb4f],
    [0xfb50, 0xfdff], [0xfe70, 0xfeff], [0x10800, 0x1083f], [0x10840, 0x1085f],
    [0x10a00, 0x10a5f], [0x10e60, 0x10e7f], [0x1e800, 0x1e8df], [0x1e900, 0x1e95f],
    [0x1ee00, 0x1eeff]
  ];

  function isRtlCodePoint(codePoint) {
    for (const [start, end] of RTL_CODE_POINT_RANGES) {
      if (codePoint >= start && codePoint <= end) return true;
    }
    return false;
  }

  function hasRtlCodePoint(text) {
    const value = String(text || '');
    for (let index = 0; index < value.length;) {
      const codePoint = value.codePointAt(index);
      if (isRtlCodePoint(codePoint)) return true;
      index += codePoint > 0xffff ? 2 : 1;
    }
    return false;
  }

  function firstStrongDirection(text) {
    const value = String(text || '');
    for (let index = 0; index < value.length;) {
      const codePoint = value.codePointAt(index);
      if (isRtlCodePoint(codePoint)) return 'rtl';
      if ((codePoint >= 0x41 && codePoint <= 0x5a) || (codePoint >= 0x61 && codePoint <= 0x7a)) return 'ltr';
      index += codePoint > 0xffff ? 2 : 1;
    }
    return null;
  }

  function stripLeadingLtr(text) {
    return String(text || '')
      .replace(/^[\s]*(?:[\w.\-]+\.[\w]{1,5})\s*/g, '')
      .replace(/https?:\/\/\S+/g, '')
      .replace(/[\w.\-]+[\/\\][\w.\-\/\\]+/g, '')
      .replace(/`[^`]+`/g, '');
  }

  function normalizeText(text) {
    return String(text || '').replace(/\s+/g, ' ').trim();
  }

  function stripDiagnosticPrefix(text) {
    return normalizeText(text)
      .replace(/^[A-Z]\d{2}\.\s*[^:\n]{1,80}:\s*/u, '')
      .replace(/^\d{1,3}\.\s*[^:\n]{1,80}:\s*/u, '')
      .trim();
  }

  function getMeaningfulText(input, skipSelector) {
    if (!input) return '';
    if (typeof input === 'string') return stripDiagnosticPrefix(input);

    const clone = input.cloneNode(true);
    if (skipSelector) {
      for (const technical of clone.querySelectorAll(skipSelector)) {
        technical.remove();
      }
    }
    return stripDiagnosticPrefix(clone.innerText || clone.textContent || '');
  }

  function classifyDirection(input, skipSelector) {
    const normalized = getMeaningfulText(input, skipSelector);
    if (!normalized) return 'neutral';

    const rtlCount = (normalized.match(RTL_RE) || []).length;
    const ltrCount = (normalized.match(LTR_RE) || []).length;

    if (rtlCount === 0 && !hasRtlCodePoint(normalized)) return 'ltr';

    const firstStrong = firstStrongDirection(normalized);
    const firstStrongIsRtl = firstStrong === 'rtl';

    if (firstStrongIsRtl) return 'rtl';
    const strippedFirstStrong = firstStrongDirection(stripLeadingLtr(normalized));
    if (strippedFirstStrong === 'rtl') return 'rtl';
    if ((rtlCount >= 3 || hasRtlCodePoint(normalized)) && rtlCount >= ltrCount * 0.25) return 'rtl';

    return 'ltr';
  }

  const LATEX_SIGNAL_RE = /[\\^_{}]|\b(?:frac|sqrt|sum|prod|int|lim|infty|cdot|times|div|leq|geq|neq|approx|partial|nabla|alpha|beta|gamma|delta|theta|lambda|mu|pi|sigma|omega|matrix|begin|end|left|right|text|mathbb|mathcal|vec|hat|bar|overline|underline)\b/;

  function hasLatexSignal(body) {
    return LATEX_SIGNAL_RE.test(String(body || ''));
  }

  function findLatexRanges(text) {
    const value = String(text || '');
    const ranges = [];
    const overlaps = (start, end) => ranges.some(([from, to]) => start < to && end > from);
    const claim = (regex, requireSignal, bodyStart, bodyEnd) => {
      regex.lastIndex = 0;
      let match;
      while ((match = regex.exec(value)) !== null) {
        const start = match.index;
        const end = match.index + match[0].length;
        if (overlaps(start, end)) continue;
        if (requireSignal && !hasLatexSignal(match[0].slice(bodyStart, match[0].length - bodyEnd))) continue;
        ranges.push([start, end]);
      }
    };

    claim(/\$\$[\s\S]+?\$\$/g, false, 0, 0);
    claim(/\\\[[\s\S]+?\\\]/g, false, 0, 0);
    claim(/\\\([\s\S]+?\\\)/g, false, 0, 0);
    claim(/\$[^$\n]+?\$/g, true, 1, 1);
    return ranges.sort((left, right) => left[0] - right[0]);
  }

  const MATH_OP_RE = /[+\-*/=<>%×÷±−≤≥≠≈→·•∙∗⋅√]/;
  const MATH_TOKEN_RE = /^(?:[0-9.,:;()[\]{}|+\-*/=<>%×÷±−≤≥≠≈→·•∙∗⋅√]+|[A-Za-z])$/;

  function isMathyToken(token) {
    return Boolean(token) && MATH_TOKEN_RE.test(token);
  }

  function isMathOperand(token) {
    return /[0-9]/.test(token) || /^[A-Za-z]$/.test(token);
  }

  function findMathRanges(text) {
    const value = String(text || '');
    if (!value || !MATH_OP_RE.test(value) || !/[0-9]/.test(value)) return [];
    const ranges = [];
    let lineOffset = 0;
    for (const line of value.split('\n')) {
      const tokens = [];
      const tokenRegex = /\S+/g;
      let match;
      while ((match = tokenRegex.exec(line)) !== null) {
        tokens.push({ value: match[0], start: match.index, end: match.index + match[0].length });
      }

      let index = 0;
      while (index < tokens.length) {
        if (!isMathyToken(tokens[index].value)) { index += 1; continue; }
        let endIndex = index;
        while (endIndex + 1 < tokens.length && isMathyToken(tokens[endIndex + 1].value)) endIndex += 1;
        let startIndex = index;
        while (startIndex <= endIndex && !isMathOperand(tokens[startIndex].value)) startIndex += 1;
        while (endIndex >= startIndex && !isMathOperand(tokens[endIndex].value)) endIndex -= 1;
        if (startIndex <= endIndex) {
          let start = lineOffset + tokens[startIndex].start;
          let end = lineOffset + tokens[endIndex].end;
          while (end > start && '.,:;'.includes(value.charAt(end - 1))) end -= 1;
          while (end > start && ',:;'.includes(value.charAt(start))) start += 1;
          const segment = value.slice(start, end);
          if (segment.length >= 2 && /[0-9]/.test(segment) && MATH_OP_RE.test(segment)) ranges.push([start, end]);
        }
        index = endIndex + 1;
      }
      lineOffset += line.length + 1;
    }
    return ranges;
  }

  function segmentText(text) {
    const value = String(text || '');
    if (!value) return [];
    const ranges = findLatexRanges(value);
    for (const numericRange of findMathRanges(value)) {
      if (!ranges.some(([start, end]) => numericRange[0] < end && numericRange[1] > start)) ranges.push(numericRange);
    }
    if (!ranges.length) return [{ type: 'text', value }];
    ranges.sort((left, right) => left[0] - right[0]);
    const segments = [];
    let position = 0;
    for (const [start, end] of ranges) {
      if (start > position) segments.push({ type: 'text', value: value.slice(position, start) });
      segments.push({ type: 'math', value: value.slice(start, end) });
      position = end;
    }
    if (position < value.length) segments.push({ type: 'text', value: value.slice(position) });
    return segments;
  }

  function cellDirection(text) {
    if (hasRtlCodePoint(text)) return 'rtl';
    if (firstStrongDirection(text) === 'ltr') return 'ltr';
    return null;
  }

  function majorityDirection(directions) {
    let rtl = 0;
    let ltr = 0;
    for (const direction of directions || []) {
      if (direction === 'rtl') rtl += 1;
      if (direction === 'ltr') ltr += 1;
    }
    return rtl > ltr ? 'rtl' : ltr > rtl ? 'ltr' : null;
  }

  function tableDirectionFromCells(headerDirections, firstColumnDirections) {
    if (headerDirections?.[0] === 'rtl' && firstColumnDirections?.[0] === 'rtl') return 'rtl';
    if (majorityDirection(headerDirections) === 'rtl') return 'rtl';
    if (majorityDirection(headerDirections) === 'ltr') return null;
    return majorityDirection(firstColumnDirections) === 'rtl' ? 'rtl' : null;
  }

  function ensureHelpers(scope) {
    if (scope.__CODEX_RTL_SHARED_HELPERS) return scope.__CODEX_RTL_SHARED_HELPERS;
    const helpers = {
      RTL_RE,
      LTR_RE,
      STRONG_RE,
      normalizeText,
      stripDiagnosticPrefix,
      getMeaningfulText,
      classifyDirection,
      hasRtlCodePoint,
      firstStrongDirection,
      stripLeadingLtr,
      findLatexRanges,
      findMathRanges,
      segmentText,
      cellDirection,
      tableDirectionFromCells
    };
    scope.__CODEX_RTL_SHARED_HELPERS = helpers;
    return helpers;
  }

  ensureHelpers(window);
})();
'@
}
