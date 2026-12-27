#ifdef _WIN32
#include <windows.h> // Include the real SDK before the policy header.
#endif
#include <CreeInputPolicy.h>
#include <CreePanelHighlight.h>
#include <cassert>
#include <iostream>
int main(){
 for (int dpi : {96,120,144,192}) {
   const int inset=2*dpi/96;
   auto paint=CreePanelHighlightInsets(true,inset,8*dpi/96,5*dpi/96);
   assert(paint.x==inset && paint.y==inset);
   assert(10*dpi/96-2*(5*dpi/96-paint.y)>=4);
   assert(CreePanelHighlightInsets(false,inset,8,5).x==0);
   assert(CreePanelHighlightInsets(true,inset,0,1).y==1);
 }
 assert(CreePanelInk(0xffffffffu,0xffadcbd5u,0xff222222u)==0xff222222u);
 assert(CreePanelInk(0xffeb6325u,0xfffff0e8u,0xff222222u)==0xffeb6325u);
 assert(CreePanelInk(0xffffffffu,0x11ffffffu,0xff222222u)==0xffffffffu);
 assert(CreePendingLatin("nihao") && CreePendingLatin("Foo123") && CreePendingLatin("xi'an"));
 assert(!CreePendingLatin("") && !CreePendingLatin("000") && !CreePendingLatin("/rq") && !CreePendingLatin("你好"));
 for (unsigned char ch:std::string_view("~!@#$%^&*()_+{}|:\"<>?")) {
    assert(CreeShiftPunctuation(ch,true,false,false));
    assert(!CreeShiftPunctuation(ch,false,false,false));
    assert(!CreeShiftPunctuation(ch,true,true,false));
    assert(!CreeShiftPunctuation(ch,true,false,true));
 }
 assert(!CreeShiftPunctuation('A',true,false,false));
 assert(CreeMatchingCloser('(')==')' && CreeMatchingCloser('_')==0);
 for(unsigned mask=0;mask<8;++mask)assert(CreeNeedsD2DText(mask&1,mask&2,mask&4)==(mask!=0));
 CreeKeySessionLease keyLease;assert(!keyLease.fresh(0));keyLease.confirm(100);assert(keyLease.fresh(100));assert(keyLease.fresh(219));assert(!keyLease.fresh(220));assert(!keyLease.fresh(99));keyLease.reset();assert(!keyLease.fresh(101));
 unsigned echoes=0;for(std::uint64_t ms=0;ms<10000;ms+=10){if(!keyLease.fresh(ms)){++echoes;keyLease.confirm(ms);}}assert(echoes==84);
 CreeRightShiftTap tap;
 assert(!tap.release(false)); tap.press(false); tap.press(false); assert(tap.release(false));
 tap.press(false); tap.other_key(false); assert(!tap.release(false));
 tap.press(true); assert(!tap.release(false)); tap.press(false);tap.reset();assert(!tap.release(false));
 tap.press(false);tap.other_key(true);assert(tap.release(false));
 tap.press(false,100);tap.press(false,400);assert(!tap.release(false,650));
 tap.press(false,100);assert(tap.release(false,300));
 CreeRightShiftTap left,right;
 left.press(false,1);right.press(left.down,2);left.other_key(false);
 assert(!left.release(right.down,3));assert(!right.release(left.down,4));
 CreeTemporaryLanguage temp;
 assert(temp.toggle(false)); assert(temp.active());assert(!temp.should_restore(true,false,false,false));
 assert(!temp.should_restore(false,false,false,false));assert(temp.should_restore(true,true,false,false));
 assert(!temp.toggle(true));assert(!temp.active());
 assert(!temp.toggle(true));assert(!temp.should_restore(false,false,false,false));assert(temp.should_restore(true,false,true,false));
 assert(temp.toggle(false));assert(!temp.active());
 assert(temp.toggle(false));assert(temp.should_restore(true,false,false,true));
 temp.reset();assert(!temp.should_restore(true,true,true,true));
 assert(CreeSameCaret(1,2,3,4,1,2,3,4));assert(!CreeSameCaret(1,2,3,4,1,2,3,5));
 assert(!CreeValidCaret(0,0,0,0));assert(!CreeValidCaret(10,20,9,30));
 assert(CreeValidCaret(0,0,0,16));assert(CreeValidCaret(-500,10,-500,28));
 CreeCaretLease lease;
 CreeRect bounds{0,0,100,100};
 lease.view=1;lease.monitor=2;lease.viewport=bounds;lease.valid=true;lease.safe_view=true;
 for(int i=0;i<1000;++i) assert(lease.may_hold(1,2,bounds));
 assert(!lease.may_hold(1,3,bounds));assert(!lease.may_hold(3,2,bounds));
 assert(!lease.may_hold(1,2,CreeRect{0,1,100,101}));
 assert(lease.retain_after_async_miss());assert(lease.retain_after_async_miss());assert(!lease.retain_after_async_miss());
 lease.confirmed();assert(lease.retain_after_async_miss());
 lease.safe_view=false;assert(!lease.may_hold(1,2,bounds));
 lease.reset();assert(!lease.may_hold(1,2,bounds));
 // Same-line changes (including wider text bounds) cannot move the anchor.
 CreeRect line{100,200,100,224};
 for(int i=0;i<10000;++i){
   assert(CreeSameCompositionLine(line,CreeRect{100+i%5,200+i%5,130+i%5,224+i%9}));
 }
 assert(!CreeSameCompositionLine(line,CreeRect{100,224,100,248}));
 assert(!CreeSameCompositionLine(line,CreeRect{111,200,111,224}));
 assert(!CreeSameCompositionLine(line,CreeRect{100,200,100,200}));
 assert(CreeExternalCaretJitter(line,CreeRect{110,200,110,224}));
 assert(!CreeExternalCaretJitter(line,CreeRect{113,200,113,224}));
 assert(!CreeExternalCaretJitter(line,CreeRect{104,224,104,248}));
 assert(!CreeExternalCaretJitter(line,CreeRect{104,200,104,200}));
 assert(CreeExternalCaretJitter(CreeRect{-3440,6,-3440,34},CreeRect{-3452,8,-3452,36}));
 CreePopupPlacement placement;CreeRect work{0,0,1000,800};
 for(int i=0;i<5000;++i){
   const long width=i%2?200:400;
   assert(placement.horizontal(900,width,line,work,true)==600);
 }
 assert(placement.horizontal(900,500,line,work,true)==500);
 assert(placement.horizontal(900,100,CreeRect{100,240,100,264},work,true)==900);
 placement.reset();assert(placement.horizontal(-120,200,line,CreeRect{-1000,0,0,800},true)==-200);
 CreePositionReads reads;
 const auto first=reads.begin();assert(first&&reads.begin()==0);
 reads.cancel();const auto second=reads.begin();
 assert(second!=first&&!reads.finish(first)&&reads.finish(second));
 assert(!reads.finish(second));assert(reads.begin());reads.cancel();
 CreeFrameCounters counters;counters.visibility(true);
 for(int i=0;i<1000;++i)counters.frame(true,100,200,300+i%2,40);
 assert(counters.shows==1&&counters.hides==0&&counters.moves==0&&counters.paints==1000);
 counters.frame(true,-400,200,300,40);assert(counters.moves==1);
 counters.frame(false,0,0,0,0);assert(counters.moves==1&&counters.failures==1);
 counters.visibility(false);assert(counters.hides==1);
 assert(CreeNearCaret(-500,10,-500,28,-498,12,-498,30));assert(!CreeNearCaret(1,2,3,4,4,2,3,4));
 CreeCandidateVisibility visibility;visibility.request(true);assert(!visibility.visible());
 visibility.located();assert(visibility.visible());visibility.request(false);assert(!visibility.visible());
 visibility.request(true);assert(!visibility.visible());visibility.located();visibility.reset();assert(!visibility.visible());
 for(unsigned dpi : {96u,120u,144u,168u,192u}) {assert(CreeStableDpi(96,dpi,true)==dpi);assert(CreeStableDpi(dpi,0,false)==dpi);assert(CreeStableDpi(dpi,0,true)==dpi);}
 assert(CreeStableDpi(0,0,false)==96);
 std::cout<<"PASS: shift tap, temporary language and caret equality\n";
}
