"use client";

import {useEffect,useLayoutEffect,useState} from "react";

export type DesktopPlatform = "mac" | "win";

export function clientPlatform(): DesktopPlatform {
  return /Mac|iPhone|iPad/.test(navigator.platform) ? "mac" : "win";
}

export function useDesktopPlatform() {
  // Static HTML cannot know the visitor's OS. Keep platform UI unpainted until
  // hydration resolves it, then reveal the matching UI before the next paint
  // and enable interactive transitions only after that initial paint settles.
  const [platform,setPlatform]=useState<DesktopPlatform|null>(null);
  const [transitionsReady,setTransitionsReady]=useState(false);
  useLayoutEffect(()=>{setPlatform(clientPlatform());},[]);
  useEffect(()=>{
    if(!platform)return;
    const frame=requestAnimationFrame(()=>setTransitionsReady(true));
    return ()=>cancelAnimationFrame(frame);
  },[platform]);
  return [platform,setPlatform,transitionsReady] as const;
}
