$ErrorActionPreference = 'SilentlyContinue'
$port = 9227
$override = @'
(()=>{
  const applyInterfaceScale=()=>{
    if(!document.documentElement)return false;
    document.documentElement.style.setProperty("zoom","80%","important");
    if(!document.getElementById("wa-match-web-layout-style")){
      const style=document.createElement("style");style.id="wa-match-web-layout-style";
      style.textContent="@media (min-width:700px){div:has(> #side){flex:0 0 342px!important;width:342px!important;min-width:342px!important;max-width:342px!important}#side{flex:1 1 auto!important;width:342px!important;height:100%!important;min-width:342px!important;max-width:342px!important;min-height:0!important}}";
      (document.head||document.documentElement).appendChild(style);
    }
    const pane=document.querySelector("#pane-side");if(pane)pane.scrollTop=0;
    return true;
  };
  applyInterfaceScale();
  document.addEventListener("DOMContentLoaded",applyInterfaceScale,{once:true});
  const apply=()=>{
    try {
      if (typeof require !== "function") return false;
      const limits=require("WAWebPinChatLimits");
      if (!limits || typeof limits.MAX_PINNED_CHATS !== "number") return false;
      const gating=require("WAWebAuraGating");
      limits.MAX_PINNED_CHATS=20;
      gating.getPinnedChatsBenefitLimit=()=>20;
      return limits.MAX_PINNED_CHATS===20 && gating.getPinnedChatsBenefitLimit()===20;
    } catch (_) { return false; }
  };
  if (!apply()) {
    const timer=setInterval(()=>{ if (apply()) clearInterval(timer); },100);
  }
  const startPinTrace=()=>{
    try{
      if(typeof require!=="function"||window.__waPinTraceStarted)return true;
      const sync=require("WAWebPinChatSync").PinChatSync;
      if(!sync||typeof sync.getLocalChatPins!=="function")return false;
      const traceKey="wa-pin-count-trace-v1";
      let history=[];try{const saved=JSON.parse(localStorage.getItem(traceKey)||"[]");if(Array.isArray(saved))history=saved.filter(x=>x&&Number.isFinite(x.at)&&Number.isFinite(x.stored)&&Number.isFinite(x.visible)).slice(-100)}catch(_){}
      window.__waPinTrace=history;let previous=history.length?JSON.stringify({stored:history[history.length-1].stored,visible:history[history.length-1].visible}) : "";
      const sample=()=>sync.getLocalChatPins().then(pins=>{
        const visible=[...document.querySelectorAll('[data-testid="cell-frame-container"]')].filter(row=>[...row.querySelectorAll("[aria-label]")].some(el=>/pinned/i.test(el.getAttribute("aria-label")||""))).length;
        const state=JSON.stringify({stored:pins.length,visible});
        if(state!==previous){window.__waPinTrace.push({at:Date.now(),stored:pins.length,visible});window.__waPinTrace.splice(0,Math.max(0,window.__waPinTrace.length-100));try{localStorage.setItem(traceKey,JSON.stringify(window.__waPinTrace))}catch(_){}previous=state}
      }).catch(()=>{});
      window.__waPinTraceStarted=true;sample();setInterval(sample,1000);return true;
    }catch(_){return false}
  };
  if(!startPinTrace()){const traceTimer=setInterval(()=>{if(startPinTrace())clearInterval(traceTimer)},250)}
  const storageKey="wa-local-extra-favorites-v1";
  const read=()=>{try{const value=JSON.parse(localStorage.getItem(storageKey)||"[]");return Array.isArray(value)?value.filter(x=>typeof x==="string"&&x.trim()):[]}catch(_){return[]}};
  const write=value=>{try{localStorage.setItem(storageKey,JSON.stringify([...new Set(value)]))}catch(_){}};
  const currentName=()=>document.querySelector('[data-testid="conversation-info-header-chat-title-name"]')?.textContent?.trim()||"";
  const nameForRow=row=>row?.querySelector('[data-testid="cell-frame-title"]')?.textContent?.trim()||"";
  const findSearchInput=()=>[...document.querySelectorAll('input[role="textbox"]')].find(input=>input.getClientRects().length>0);
  const openLocalPinnedChat=name=>{
    if(!name)return;
    const openFromChatModel=()=>{
      try{
        const models=require("WAWebChatCollection").ChatCollection?._models||[];
        const byTitle=models.filter(chat=>chat.formattedTitle===name);
        const byName=models.filter(chat=>chat.name===name||chat.contact?.name===name);
        const chat=byTitle.length===1?byTitle[0]:byTitle.length===0&&byName.length===1?byName[0]:null;
        if(!chat)return false;
        const result=require("WAWebCmd").Cmd.openChatBottom({chat});
        if(result&&typeof result.catch==="function")result.catch(()=>{});
        return true;
      }catch(_){return false}
    };
    const openLoaded=()=>{
      const liveRows=[...document.querySelectorAll('[data-testid="cell-frame-container"]')];
      let live=liveRows.find(candidate=>nameForRow(candidate)===name);
      const searchInput=findSearchInput();
      if(!live&&searchInput?.value===name){const matches=liveRows.filter(candidate=>nameForRow(candidate).includes(name));if(matches.length===1)live=matches[0]}
      if(!live)return false;
      const title=live.querySelector('[data-testid="cell-frame-title"]');
      if(!title)return false;
      title.dispatchEvent(new MouseEvent("mousedown",{bubbles:true,cancelable:true,button:0,buttons:1}));
      title.dispatchEvent(new MouseEvent("mouseup",{bubbles:true,cancelable:true,button:0,buttons:0}));
      title.dispatchEvent(new MouseEvent("click",{bubbles:true,cancelable:true,button:0,buttons:0}));
      return true;
    };
    if(openFromChatModel())return;
    if(openLoaded())return;
    const opening=window.__waLocalPinOpeningChatsV3||(window.__waLocalPinOpeningChatsV3=new Set());
    if(opening.has(name))return;
    opening.add(name);
    let input=findSearchInput();
    if(!input){document.querySelector('button[aria-label="Search"]')?.click();input=findSearchInput()}
    if(!input){opening.delete(name);return}
    const setter=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,"value")?.set;
    if(setter)setter.call(input,name);else input.value=name;
    input.dispatchEvent(new InputEvent("input",{bubbles:true,inputType:"insertText",data:name}));
    let attempts=0;
    const timer=setInterval(()=>{
      if(openLoaded()){clearInterval(timer);opening.delete(name);return}
      if(++attempts>=60){clearInterval(timer);opening.delete(name)}
    },100);
  };
  if(!window.__waLocalPinUnpinIconClickListenerV1){
    window.addEventListener("click",event=>{
      const marker=event.target instanceof Element?event.target.closest('#wa-local-extra-favorites [data-wa-local-pinned-row] [aria-label="Pinned chat"]'):null;
      const row=marker?.closest('[data-wa-local-pinned-row]');
      if(!row)return;
      const name=row.dataset.waLocalChatName||"";
      if(!name||!read().includes(name))return;
      event.preventDefault();event.stopImmediatePropagation();
      write(read().filter(item=>item!==name));
      schedule();
    },true);
    window.__waLocalPinUnpinIconClickListenerV1=true;
  }
  if(!window.__waLocalPinDirectOpenListenerV1){
    document.addEventListener("click",event=>{
      const row=event.target instanceof Element?event.target.closest('[data-wa-local-pinned-row]'):null;
      if(!row)return;
      event.preventDefault();event.stopImmediatePropagation();
      openLocalPinnedChat(row.dataset.waLocalChatName||row.querySelector("span")?.textContent?.trim()||"");
    },true);
    document.addEventListener("keydown",event=>{
      if(event.key!=="Enter"&&event.key!==" ")return;
      const row=event.target instanceof Element?event.target.closest('[data-wa-local-pinned-row]'):null;
      if(!row)return;
      event.preventDefault();event.stopImmediatePropagation();
      openLocalPinnedChat(row.dataset.waLocalChatName||row.querySelector("span")?.textContent?.trim()||"");
    },true);
    window.__waLocalPinDirectOpenListenerV1=true;
  }
  const openLocalPinContextMenu=name=>{
    if(!name)return;
    const findSource=()=>{
      const rows=[...document.querySelectorAll('[data-testid="cell-frame-container"]')];
      const exact=rows.find(row=>nameForRow(row)===name);
      if(exact)return exact;
      const partial=rows.filter(row=>nameForRow(row).includes(name));
      return partial.length===1?partial[0]:null;
    };
    const dispatch=source=>{
      const rect=source.getBoundingClientRect();
      const title=source.querySelector('[data-testid="cell-frame-title"]')||source;
      title.dispatchEvent(new MouseEvent("contextmenu",{bubbles:true,cancelable:true,view:window,button:2,buttons:2,clientX:Math.max(rect.left+8,0),clientY:Math.max(rect.top+8,0)}));
    };
    const source=findSource();
    if(source){dispatch(source);return}
    const opening=window.__waLocalPinContextOpening||(window.__waLocalPinContextOpening=new Set());
    if(opening.has(name))return;
    opening.add(name);
    let input=findSearchInput();
    if(!input){document.querySelector('button[aria-label="Search"]')?.click();input=findSearchInput()}
    if(!input){opening.delete(name);return}
    const setter=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,"value")?.set;
    if(setter)setter.call(input,name);else input.value=name;
    input.dispatchEvent(new InputEvent("input",{bubbles:true,inputType:"insertText",data:name}));
    let attempts=0;
    const timer=setInterval(()=>{
      const match=findSource();
      if(match){clearInterval(timer);opening.delete(name);dispatch(match);return}
      if(++attempts>=60){clearInterval(timer);opening.delete(name)}
    },100);
  };
  const bindFallbackOpen=row=>{
    if(row.dataset.waLocalPinOpenBound==="v3")return;
    row.dataset.waLocalPinOpenBound="v3";
    const open=()=>openLocalPinnedChat(row.querySelector("span")?.textContent?.trim()||"");
    row.addEventListener("click",open);
    row.addEventListener("keydown",event=>{if(event.key==="Enter"||event.key===" "){event.preventDefault();open()}});
  };
  if(!window.__waLocalPinContextListenerInstalled){
    document.addEventListener("contextmenu",event=>{
      const row=event.target instanceof Element?event.target.closest('[data-testid="cell-frame-container"]'):null;
      if(!row)return;
      window.__waLocalPinContextTarget={name:nameForRow(row),nativePinned:!!row.querySelector('[aria-label="Pinned chat"]')};
    },true);
    window.__waLocalPinContextListenerInstalled=true;
  }
  if(!window.__waLocalPinMenuTriggerListenerInstalled){
    document.addEventListener("click",event=>{
      const trigger=event.target instanceof Element?event.target.closest('[aria-label="Menu"],[title="Menu"]'):null;
      const row=trigger?.closest('[data-testid="cell-frame-container"]');
      if(row)window.__waLocalPinContextTarget={name:nameForRow(row),nativePinned:!!row.querySelector('[aria-label="Pinned chat"]')};
    },true);
    window.__waLocalPinMenuTriggerListenerInstalled=true;
  }
  if(!window.__waLocalPinLocalContextListenerInstalledV2){
    document.addEventListener("contextmenu",event=>{
      const row=event.target instanceof Element?event.target.closest('[data-wa-local-pinned-row]'):null;
      if(!row)return;
      event.preventDefault();event.stopImmediatePropagation();
      const name=row.dataset.waLocalChatName||row.querySelector("span")?.textContent?.trim()||"";
      openLocalPinContextMenu(name);
    },true);
    window.__waLocalPinLocalContextListenerInstalledV2=true;
  }
  const installLocalPinMenuItem=()=>{
    const menu=[...document.querySelectorAll('[role="menu"]')].find(candidate=>[...candidate.querySelectorAll('[role="menuitem"]')].some(item=>/^(pin|unpin) chat$/i.test((item.getAttribute("aria-label")||item.innerText||"").trim())));
    if(!menu)return;
    const nativeItem=[...menu.querySelectorAll('[role="menuitem"]')].find(item=>/^(pin|unpin) chat$/i.test((item.getAttribute("aria-label")||item.innerText||"").trim()));
    if(!nativeItem)return;
    let localItem=menu.querySelector("#wa-local-pin-menu-item");
    if(!localItem){
      localItem=nativeItem.cloneNode(true);localItem.id="wa-local-pin-menu-item";localItem.dataset.waLocalPinMenu="true";
      localItem.addEventListener("click",event=>{
        event.preventDefault();
        const target=window.__waLocalPinContextTarget;
        const name=target?.name||currentName();
        if(!name||localItem.disabled)return;
        const favorites=read();
        write(favorites.includes(name)?favorites.filter(item=>item!==name):[...favorites,name]);
        schedule();
        setTimeout(()=>document.dispatchEvent(new KeyboardEvent("keydown",{key:"Escape",bubbles:true,cancelable:true})),0);
      });
      nativeItem.insertAdjacentElement("afterend",localItem);
    }
    const target=window.__waLocalPinContextTarget;
    const name=target?.name||currentName();
    const nativePinned=(target?.nativePinned??false)||/^unpin chat$/i.test((nativeItem.getAttribute("aria-label")||nativeItem.innerText||"").trim());
    const alreadyLocal=name&&read().includes(name);
    const label=alreadyLocal?"Remove local pin":"Local pin";
    const labelNode=[...localItem.querySelectorAll("span")].find(span=>/^(pin|unpin) chat$/i.test(span.textContent.trim())||/^(local pin|remove local pin)$/i.test(span.textContent.trim()));
    if(labelNode)labelNode.textContent=label;
    localItem.setAttribute("aria-label",label);localItem.title=nativePinned&&!alreadyLocal?"Already pinned in WhatsApp":label;localItem.disabled=!!nativePinned&&!alreadyLocal;
  };
  if(!window.__waLocalPinMenuStateRefreshV1){
    window.__waLocalPinMenuStateRefreshV1=setInterval(()=>{
      const item=document.querySelector("#wa-local-pin-menu-item");
      if(!item)return;
      const target=window.__waLocalPinContextTarget,name=target?.name||currentName(),alreadyLocal=!!name&&read().includes(name);
      const nativePinned=!!target?.nativePinned||/^unpin chat$/i.test((item.parentElement?.querySelector('[role="menuitem"]:not(#wa-local-pin-menu-item)')?.getAttribute("aria-label")||item.parentElement?.querySelector('[role="menuitem"]:not(#wa-local-pin-menu-item)')?.innerText||"").trim());
      item.disabled=nativePinned&&!alreadyLocal;item.title=nativePinned&&!alreadyLocal?"Already pinned in WhatsApp":alreadyLocal?"Remove local pin":"Local pin";
    },100);
  }
  const mount=()=>{
    if(document.head&&!document.getElementById("wa-local-extra-favorites-style")){
      const style=document.createElement("style");style.id="wa-local-extra-favorites-style";
      style.textContent="#wa-local-extra-favorite-toggle:disabled{opacity:1!important;filter:none!important;cursor:default!important}#wa-local-extra-favorite-toggle svg{width:20px;height:20px;flex:none}";
      document.head.appendChild(style);
    }
    const chatList=document.querySelector('[data-testid="chat-list"]');
    const title=document.querySelector('[data-testid="conversation-info-header-chat-title-name"]');
    const listHost=chatList?.parentElement;
    if(listHost){
      let panel=document.getElementById("wa-local-extra-favorites");
      if(!panel||panel.dataset.version!=="v4"){
        panel?.remove();
        panel=document.createElement("section");panel.id="wa-local-extra-favorites";panel.dataset.version="v4";
        Object.assign(panel.style,{boxSizing:"border-box",padding:"0",maxHeight:"300px",overflowY:"auto",borderBottom:"1px solid var(--border-default, rgba(134,150,160,.2))",fontFamily:"inherit",fontSize:"12px"});
        const heading=document.createElement("div");heading.textContent="Local pins";heading.style.cssText="font-weight:600;margin:0 0 6px";
        const list=document.createElement("div");list.id="wa-local-extra-favorite-list";
        panel.append(heading,list);
        listHost.insertBefore(panel,chatList);
      }
      panel.querySelector("#wa-local-extra-favorite-toggle")?.remove();
      Object.assign(panel.style,{padding:"0",maxHeight:"300px",overflowY:"auto",fontSize:"12px"});
      if(panel.parentElement!==listHost||panel.nextElementSibling!==chatList)listHost.insertBefore(panel,chatList);
      const favorites=read();
      const list=panel.querySelector("#wa-local-extra-favorite-list"),signature="v4:"+JSON.stringify(favorites),liveRows=[...document.querySelectorAll('[data-testid="cell-frame-container"]')];
      const renderVersion=signature+"|native-chat-row-v1";
      list?.querySelectorAll('[data-wa-local-pinned-row]').forEach((row,index)=>{row.dataset.waLocalChatName=favorites[index]||row.dataset.waLocalChatName||""});
      if(list&&[...list.querySelectorAll('[data-wa-local-pinned-row="fallback"]')].some(fallback=>{const name=fallback.querySelector("span")?.textContent?.trim()||"";return liveRows.filter(row=>nameForRow(row).includes(name)).length===1}))panel.dataset.localRowsSignature="refresh-native-row";
      if(list&&[...list.querySelectorAll('[data-wa-local-pinned-row="true"]')].some(row=>!row.querySelector('[aria-label="Pinned chat"]')))panel.dataset.localRowsSignature="refresh-native-pin-marker";
      if(list&&[...list.querySelectorAll('[data-wa-local-pinned-row="true"]')].some(row=>row.dataset.waLocalPinOpenBound!=="v3"))panel.dataset.localRowsSignature="refresh-local-open-handler";
      if(list&&panel.dataset.localRowsSignature!==renderVersion){
        const markerTemplate=document.querySelector('[data-testid="cell-frame-container"] [aria-label="Pinned chat"]')||document.querySelector('#wa-local-extra-favorite-list [aria-label="Pinned chat"]');
        panel.dataset.signature=signature;panel.dataset.localRowsSignature=renderVersion;list.replaceChildren();
        if(!favorites.length){const hint=document.createElement("div");hint.textContent="Right-click a chat and choose Local pin.";hint.style.cssText="padding:8px 12px;opacity:.75";list.appendChild(hint)}
        for(const name of favorites){
          const exactSource=liveRows.find(row=>nameForRow(row)===name),partialSources=exactSource?[]:liveRows.filter(row=>nameForRow(row).includes(name)),source=exactSource||(partialSources.length===1?partialSources[0]:null),chatName=source?nameForRow(source):name;
          if(source){
            const row=source.cloneNode(true);row.removeAttribute("data-testid");row.setAttribute("role","button");row.setAttribute("tabindex","0");row.setAttribute("aria-label","Local pin chat");row.dataset.waLocalPinnedRow="true";row.dataset.waLocalChatName=chatName;row.dataset.waLocalPinOpenBound="v3";row.style.cursor="pointer";
            row.querySelectorAll("[data-testid],[id]").forEach(node=>{node.removeAttribute("data-testid");node.removeAttribute("id")});
            if(!row.querySelector('[aria-label="Pinned chat"]')&&markerTemplate){const cells=row.querySelectorAll('[role="gridcell"]'),slot=cells[1]?.firstElementChild;if(slot)slot.appendChild(markerTemplate.cloneNode(true))}
            row.querySelectorAll('[aria-label="Pinned chat"]').forEach(marker=>{marker.title="Click to remove local pin";marker.style.cursor="pointer"});
            row.querySelectorAll("[role]").forEach(node=>node.removeAttribute("role"));
            const open=()=>openLocalPinnedChat(chatName);
            row.addEventListener("click",open);row.addEventListener("keydown",event=>{if(event.key==="Enter"||event.key===" "){event.preventDefault();open()}});list.appendChild(row);
          }else{
            const row=document.createElement("div");row.dataset.waLocalPinnedRow="fallback";row.dataset.waLocalChatName=name;row.setAttribute("role","button");row.setAttribute("tabindex","0");row.setAttribute("aria-label","Local pin chat");row.style.cssText="height:72px;display:flex;align-items:center;gap:14px;padding:0 16px;box-sizing:border-box;border-bottom:1px solid var(--border-default, rgba(134,150,160,.12));cursor:pointer";
            const label=document.createElement("span");label.textContent=name;label.style.cssText="flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap";
            if(markerTemplate){const marker=markerTemplate.cloneNode(true);marker.title="Click to remove local pin";marker.style.cursor="pointer";row.appendChild(marker)}row.insertBefore(label,row.firstChild);list.appendChild(row);bindFallbackOpen(row);
          }
        }
      }
      if(list){
        const markerTemplate=document.querySelector('[data-testid="cell-frame-container"] [aria-label="Pinned chat"]')||panel.querySelector('[data-wa-local-pinned-row] [aria-label="Pinned chat"]');
        for(const localRow of list.querySelectorAll('[data-wa-local-pinned-row="true"]')){
          const name=localRow.dataset.waLocalChatName||"",exact=liveRows.find(row=>nameForRow(row)===name),partial=exact?[]:liveRows.filter(row=>nameForRow(row).includes(name)),source=exact||(partial.length===1?partial[0]:null);
          if(!source||(source.innerText||"").trim()===(localRow.innerText||"").trim()||!(source.innerText||"").trim())continue;
          const snapshot=source.cloneNode(true);
          snapshot.querySelectorAll("[data-testid],[id]").forEach(node=>{node.removeAttribute("data-testid");node.removeAttribute("id")});
          if(!snapshot.querySelector('[aria-label="Pinned chat"]')&&markerTemplate){const cells=snapshot.querySelectorAll('[role="gridcell"]'),slot=cells[1]?.firstElementChild;if(slot)slot.appendChild(markerTemplate.cloneNode(true))}
          snapshot.querySelectorAll("[role]").forEach(node=>node.removeAttribute("role"));
          localRow.replaceChildren(...Array.from(snapshot.childNodes));
          localRow.querySelectorAll('[aria-label="Pinned chat"]').forEach(marker=>{marker.title="Click to remove local pin";marker.style.cursor="pointer"});
        }
      }
      panel.querySelectorAll('[data-wa-local-pinned-row] [aria-label="Pinned chat"]').forEach(marker=>{marker.title="Click to remove local pin";marker.style.cursor="pointer"});
      panel.querySelectorAll('[data-wa-local-pinned-row="fallback"]').forEach(bindFallbackOpen);
      const name=currentName();
      const titleNode=[...document.querySelectorAll('[data-testid="cell-frame-title"]')].find(node=>node.textContent.trim()===name),row=titleNode?.closest('[role="row"]');
      const nativePinned=!!row&&[...row.querySelectorAll("[aria-label]")].some(el=>/\bpinned\b/i.test(el.getAttribute("aria-label")||""));
    }
    installLocalPinMenuItem();
    document.querySelectorAll("#wa-local-extra-favorite-toggle").forEach(button=>{if(!button.closest("#wa-local-extra-favorites"))button.remove()});
  };
  let queued=false;
  const schedule=()=>{if(queued)return;queued=true;setTimeout(()=>{queued=false;mount()},120)};
  if(!window.__waLocalPinSnapshotRefreshIntervalV1)window.__waLocalPinSnapshotRefreshIntervalV1=setInterval(schedule,1500);
  const observer=new MutationObserver(schedule);
  const start=()=>{if(document.documentElement&&!observerStarted){observer.observe(document.documentElement,{childList:true,subtree:true});observerStarted=true}mount()};
  let observerStarted=false;
  if(document.documentElement)start();else document.addEventListener("DOMContentLoaded",start,{once:true});
})();
'@

function Send-CdpCommand([System.Net.WebSockets.ClientWebSocket]$Socket, [int]$Id, [string]$Method, [hashtable]$Params) {
  $body = @{ id = $Id; method = $Method; params = $Params } | ConvertTo-Json -Depth 10 -Compress
  $bytes = [Text.Encoding]::UTF8.GetBytes($body)
  $Socket.SendAsync([ArraySegment[byte]]::new($bytes), [System.Net.WebSockets.WebSocketMessageType]::Text, $true, [Threading.CancellationToken]::None).GetAwaiter().GetResult() | Out-Null
  $buffer = [byte[]]::new(65536)
  do {
    $message = [System.IO.MemoryStream]::new()
    do {
      $received = $Socket.ReceiveAsync([ArraySegment[byte]]::new($buffer), [Threading.CancellationToken]::None).GetAwaiter().GetResult()
      if ($received.MessageType -eq [System.Net.WebSockets.WebSocketMessageType]::Close) { throw 'DevTools target closed' }
      $message.Write($buffer, 0, $received.Count)
    } while (-not $received.EndOfMessage)
    $reply = [Text.Encoding]::UTF8.GetString($message.ToArray()) | ConvertFrom-Json
  } while ($reply.id -ne $Id)
  if ($reply.error) { throw $reply.error.message }
  return $reply
}

while ($true) {
  $socket = $null
  try {
    $targets = Invoke-RestMethod -Uri "http://127.0.0.1:$port/json/list" -TimeoutSec 2
    $target = $targets | Where-Object { $_.type -eq 'page' -and $_.url -like 'https://web.whatsapp.com/*' } | Select-Object -First 1
    if ($target) {
      $socket = [System.Net.WebSockets.ClientWebSocket]::new()
      $socket.ConnectAsync([Uri]$target.webSocketDebuggerUrl, [Threading.CancellationToken]::None).GetAwaiter().GetResult()
      Send-CdpCommand $socket 1 'Page.addScriptToEvaluateOnNewDocument' @{ source = $override } | Out-Null
      Send-CdpCommand $socket 2 'Runtime.evaluate' @{ expression = $override; returnByValue = $true } | Out-Null
      while ($socket.State -eq [System.Net.WebSockets.WebSocketState]::Open) {
        $buffer = [byte[]]::new(65536)
        $cts = [Threading.CancellationTokenSource]::new(1000)
        try {
          $socket.ReceiveAsync([ArraySegment[byte]]::new($buffer), $cts.Token).GetAwaiter().GetResult() | Out-Null
        } catch [System.OperationCanceledException] {
        } finally {
          $cts.Dispose()
        }
      }
    }
  } catch {
  } finally {
    if ($socket) { $socket.Dispose() }
  }
  Start-Sleep -Seconds 2
}
