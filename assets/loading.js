/* GSS Kugiji shared loader for navigation between portal features/pages */
(()=>{"use strict";
if(document.getElementById("gssPageLoader"))return;
const loader=document.createElement("div");
loader.id="gssPageLoader";
loader.setAttribute("role","status");
loader.setAttribute("aria-live","polite");
loader.setAttribute("aria-label","Loading GSS Kugiji page");
loader.innerHTML='<span class="gss-loader-spinner" aria-hidden="true"></span><span>Loading, please wait…</span><span class="gss-loader-school">GOVERNMENT SECONDARY SCHOOL KUGIJI</span>';
document.body.appendChild(loader);
let timer;
function show(){clearTimeout(timer);loader.classList.add("is-visible");}
function hide(){clearTimeout(timer);loader.classList.remove("is-visible");}
document.addEventListener("click",event=>{
 const link=event.target.closest("a[href]");
 if(!link||event.defaultPrevented||event.button!==0||event.metaKey||event.ctrlKey||event.shiftKey||event.altKey)return;
 if(link.target&&link.target!=="_self"||link.hasAttribute("download"))return;
 let url;try{url=new URL(link.href,location.href)}catch{return}
 if(url.origin!==location.origin||url.pathname===location.pathname&&url.search===location.search)return;
 if(url.hash&&url.pathname===location.pathname&&url.search===location.search)return;
 show();
 timer=setTimeout(hide,12000);
},true);
window.addEventListener("pageshow",hide);
window.addEventListener("pagehide",()=>{});
})();