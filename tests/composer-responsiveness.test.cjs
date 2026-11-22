const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const read = file => fs.readFileSync(path.join(__dirname, '../src/codex', file), 'utf8');
function section(source, start, end) {
  const a = source.indexOf(start);
  const b = source.indexOf(end, a);
  assert.ok(a >= 0 && b > a, start);
  return source.slice(a, b);
}
class Element {
  constructor({editor = false, surface = false, descendant = false} = {}) {
    Object.assign(this, {editor, surface, descendant});
  }
  closest(selector) {
    if (selector.includes('ProseMirror')) return this.editor ? this : null;
    return this.surface ? this : null;
  }
  matches() { return this.surface; }
  querySelector() { return this.descendant ? this : null; }
}
const newChat = read('new-chat-button.ps1');
const context = {
  Element,
  COMPOSER_EDITOR_SELECTOR: '.ProseMirror',
  COMPOSER_SURFACE_SELECTOR: '[composer-root]',
};
vm.createContext(context);
vm.runInContext(section(newChat, '  function mutationTouchesComposerSurface(', '  const observeComposerSurface'), context);
assert.equal(context.mutationTouchesComposerSurface({target: new Element({editor:true}), addedNodes:[new Element()]}), false, 'typing must not reinstall composer controls');
assert.equal(context.mutationTouchesComposerSurface({target: new Element({surface:true})}), true, 'a changed utility row must still reconcile');
assert.equal(context.mutationTouchesComposerSurface({target: new Element(), addedNodes:[new Element({descendant:true})]}), true, 'a replaced composer must still be discovered');
assert.equal(context.mutationTouchesComposerSurface({target: new Element(), addedNodes:[new Element()]}), false, 'unrelated badges must not reinstall the composer');

// Replaying reconciliation must reach a fixed point for every branch label.
// Previously the fallback anchor was the other Plus button: each replay
// moved both buttons and triggered another round of mutation observers.
for (const branchName of ['main', 'feature/example', 'unknown', 'Local']) {
  let moves = 0;
  const row = {children:[]};
  function node(text, kind) {
    return {
      textContent:text, style:{},
      matches: () => Boolean(kind),
      get nextElementSibling() { return row.children[row.children.indexOf(this)+1] || null; },
      get nextSibling() { return this.nextElementSibling; }
    };
  }
  const branch = node(branchName), chat = node('New chat','chat'), commit = node('Commit or push','commit');
  row.children = [branch,chat,commit];
  row.querySelector = () => chat;
  row.insertBefore = (child, before) => {
    moves++;
    row.children.splice(row.children.indexOf(child),1);
    row.children.splice(before ? row.children.indexOf(before) : row.children.length,0,child);
  };
  row.appendChild = child => row.insertBefore(child,null);
  Object.defineProperty(row,'lastElementChild',{get:()=>row.children.at(-1)});
  const placement = {isElement:()=>true, normalizeText:text=>text.trim(),BUTTON_ATTR:'new-chat',COMMIT_PUSH_BUTTON_ATTR:'commit'};
  vm.createContext(placement);
  vm.runInContext(section(newChat,'  function findComposerUtilityBarAnchor(', '  function utilityBarRow(') +
    section(newChat,'  function placeNewChatButton(', '  function installCommitPushButton('),placement);
  for(let i=0;i<100;i++) {
    placement.placeNewChatButton(row,chat);
    placement.placeCommitPushButton(row,commit);
  }
  assert.equal(moves,0, `stable utility row must not move any buttons for ${branchName}`);
}

const rtlSurfaceContext = {Element, RTL_SURFACE_SELECTOR:'[conversation]'};
vm.createContext(rtlSurfaceContext);
vm.runInContext(section(read('rtl-payload.ps1'), '  function mutationTouchesRtlSurface(', '  const observer = new MutationObserver((records) => {'), rtlSurfaceContext);
assert.equal(rtlSurfaceContext.mutationTouchesRtlSurface({target:new Element()}), false, 'unrelated UI must not clone conversation prose');
assert.equal(rtlSurfaceContext.mutationTouchesRtlSurface({target:new Element({surface:true})}), true, 'streaming prose must still get RTL processing');
assert.equal(rtlSurfaceContext.mutationTouchesRtlSurface({target:new Element(), addedNodes:[new Element({descendant:true})]}), true, 'cached conversation mounting must still get RTL processing');

// Repeated badge updates must not write text or read scrollWidth again.
const badgeSource = read('context-badge.ps1');
let text = '', writes = 0, measures = 0, width = 400;
const badge = {
  get textContent() { return text; },
  set textContent(value) { text = value; writes++; },
  get scrollWidth() { measures++; return 100; }
};
const fitContext = {getBadgeAvailableWidth: () => width};
vm.createContext(fitContext);
vm.runInContext(section(badgeSource, '  function fitBadgeText(', '  function ensureBadge('), fitContext);
fitContext.fitBadgeText({}, badge, 'Plus');
for (let i=0; i<100; i++) fitContext.fitBadgeText({}, badge, 'Plus');
assert.equal(writes, 1);
assert.equal(measures, 1);
width = 500;
fitContext.fitBadgeText({}, badge, 'Plus');
assert.equal(measures, 2, 'resize must invalidate the measurement');
fitContext.fitBadgeText({}, badge, 'Plus changed');
assert.equal(text, 'Plus changed', 'usage/title changes must still render');

// RTL classification must work without the layout-triggering innerText read.
const rtl = read('rtl-payload.ps1');
const attrs = new Map();
const composer = {
  textContent: 'שלום', style: {},
  get innerText() { throw Error('forced layout read during typing'); },
  matches: selector => selector === 'div.ProseMirror',
  hasAttribute: name => attrs.has(name),
  getAttribute: name => attrs.get(name),
  setAttribute: (name,value) => attrs.set(name,value)
};
const rtlContext = {
  COMPOSER_SELECTOR: '.ProseMirror',
  document: {querySelectorAll: () => [composer]},
  classifyDirection: text => /[א-ת]/.test(text) ? 'rtl' : text ? 'ltr' : 'neutral',
  shouldSkipElement: () => false
};
vm.createContext(rtlContext);
vm.runInContext(section(rtl, '  function processComposers()', '  function getRequestCards()'), rtlContext);
for (const [text, direction, align] of [['שלום','rtl','right'],['hello','ltr','left'],['','auto','start']]) {
  composer.textContent = text;
  rtlContext.processComposers();
  assert.equal(attrs.get('dir'), direction);
  assert.equal(composer.style.textAlign, align);
}

// A hidden pillar is the normal state while typing: no layout read or write.
let layoutReads = 0, markerWrites = 0;
const pillar = {
  hasAttribute: () => true,
  getBoundingClientRect: () => { layoutReads++; return {width: 50}; },
  setAttribute: () => markerWrites++, removeAttribute: () => markerWrites++
};
const pillarContext = {findPillar: () => pillar, APP_NAV_PILLAR_HIDDEN_ATTR:'hidden', rememberedWidth:0};
vm.createContext(pillarContext);
vm.runInContext(section(rtl, '    function setPillarHidden(', '    function updateVisibility('), pillarContext);
for (let i=0; i<100; i++) pillarContext.setPillarHidden(true);
assert.equal(layoutReads, 0);
assert.equal(markerWrites, 0);
pillarContext.setPillarHidden(false);
assert.equal(markerWrites, 1, 'edge hover must still reveal the pillar');

// Retry polling must not measure every ordinary app button twice per second.
const buttons = Array.from({length:200}, () => ({textContent:'Open', disabled:false}));
const retry = {textContent:'Retry', disabled:false};
buttons.push(retry);
const measured = [];
const retryContext = {
  readCapacityFlags: () => [], CAPACITY_FLAG_PATTERN: /capacity/, CAPACITY_ERROR_PATTERN:/capacity/,
  document: {querySelectorAll: () => buttons},
  isVisible: button => { measured.push(button); return true; },
  normalizeText: text => String(text || '').trim()
};
vm.createContext(retryContext);
vm.runInContext(section(read('auto-continue.ps1'), '  const findCapacityRetry =', '  const scanCapacityRetry =') + '\nglobalThis.findRetry = findCapacityRetry;', retryContext);
retryContext.findRetry();
assert.deepEqual(measured, [retry]);

const sidebar = read('sidebar-paging.ps1');
const sidebarContext = {normalizeText: text => String(text || '').trim()};
vm.createContext(sidebarContext);
vm.runInContext(section(sidebar,'  function textOf(', '  function getSidebarSectionTitle('),sidebarContext);
assert.equal(sidebarContext.textOf({textContent:' Thread ', get innerText(){throw Error('layout read');}}),'Thread');

const classes = {remove(){},add(){},contains(){return false;}};
const indentButton = {style:{},classList:classes};
const indentChild = {style:{paddingLeft:'12px'},classList:classes};
const indentRow = {style:{},classList:classes,parentElement:null,querySelector: selector => selector === '[role="button"]' ? indentButton : null,querySelectorAll:()=>[indentChild]};
const indentContext = {getComputedStyle:()=>{throw Error('layout read during row writes');},SYNTHETIC_LIST_ATTR:'list',SYNTHETIC_SECTION_ATTR:'section'};
vm.createContext(indentContext);
vm.runInContext(section(sidebar,'  function applySyntheticThreadIndent(', '  function createSyntheticThreadRow('),indentContext);
indentContext.applySyntheticThreadIndent(indentRow);
assert.equal(indentChild.style.paddingLeft,'0px');
assert.equal(indentButton.style.paddingLeft,'8px');

let titleText = 'Stable title', titleWrites = 0;
const titleContext = {
  THREAD_PROJECT_MARKER_ATTR:'project-marker',markerText:'',renderedBaseLabel:'Stable title',
  normalizeText: text => text.trim(),titleHost:{querySelectorAll:()=>[]},
  titleElement:{get textContent(){return titleText;},set textContent(value){titleText=value;titleWrites++;}}
};
vm.createContext(titleContext);
const titleUpdate = section(sidebar,'      const existingMarkers =', '      for (const timestampSpan of Array.from(labelRow.querySelectorAll(LEGACY_TIMESTAMP_SUFFIX_SELECTOR)))');
for(let i=0;i<100;i++)vm.runInContext('{'+titleUpdate+'}',titleContext);
assert.equal(titleWrites,0,'unchanged sidebar labels must not recreate text nodes');
titleContext.renderedBaseLabel='Renamed title';
vm.runInContext('{'+titleUpdate+'}',titleContext);
assert.equal(titleWrites,1,'renaming a thread must still update its label');

let catalogReads = 0, fiberReads = 0;
const projectGroup = {projectId:'project-a',label:'Project A',path:'project-a',rootPaths:[],threadKeys:['thread-a']};
const sharedFiber = {get memoizedProps(){fiberReads++;return {projectGroups:[projectGroup]};},memoizedState:null,return:null};
const catalogContext = {
  reconciliationCache:new Map(),
  getLiveSidebarCatalog:()=>{catalogReads++;return {projectGroups:[projectGroup]};},
  normalizeProjectId:value=>String(value||''),normalizeLiveThreadKey:value=>value,
  normalizeText:value=>String(value||''),getProjectTitleFromGroup:group=>group.label,
  SIDEBAR_ROOT_SELECTOR:'sidebar',
  document:{querySelectorAll:selector=>selector.includes('section-toggle') ? [{},{}] : [],querySelector:()=>null},
  getReactFiberCandidates:()=>[sharedFiber],resolveSidebarSectionList:()=>null,getSidebarRows:()=>[]
};
vm.createContext(catalogContext);
vm.runInContext(section(sidebar,'  function getReconciliationValue(', '  function getReconciliationRowValue(') +
  section(sidebar,'  function getLiveProjectCatalogGroups(', '  function getProjectTitleForPath('),catalogContext);
for(let i=0;i<100;i++) {
  assert.equal(catalogContext.getLiveProjectCatalogGroups()[0].label,'Project A');
  assert.equal(catalogContext.getProjectTitleMap().get('project-a'),'Project A');
}
assert.equal(catalogReads,1,'rows must share one project catalog snapshot per reconciliation');
assert.equal(fiberReads,5,'shared React ancestors must be examined only once per snapshot');
catalogContext.reconciliationCache=new Map();
catalogContext.getProjectTitleMap();
assert.equal(catalogReads,2,'the next reconciliation must refresh the project snapshot');
console.log('Composer responsiveness regressions passed.');
