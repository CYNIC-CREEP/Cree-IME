#pragma once
#include <cstdint>
#include <string_view>

// Only printable symbols produced by Shift. The OS has already mapped the
// active keyboard layout. Never reinterpret a plain key or a command chord.
inline bool CreeShiftPunctuation(unsigned symbol,bool shift,bool up,bool command){
  constexpr std::string_view punctuation="~!@#$%^&*()_+{}|:\"<>?";
  return shift && !up && !command && symbol<128 &&
         punctuation.find(static_cast<char>(symbol))!=std::string_view::npos;
}
inline bool CreePendingLatin(std::string_view raw) {
  bool letter=false;
  for (unsigned char c:raw) {
    if ((c>='a' && c<='z') || (c>='A' && c<='Z')) letter=true;
    else if (!letter || !((c>='0' && c<='9') || c=='\'')) return false;
  }
  return letter;
}
inline char CreeMatchingCloser(unsigned opening) {
  return opening=='('?')':opening=='{'?'}':opening=='<'?'>':opening=='"'?'"':0;
}
// Icon/background-only GDI frames must not start an empty D2D transaction.
constexpr bool CreeNeedsD2DText(bool aux,bool externalPreedit,bool candidates){return aux||externalPreedit||candidates;}
// Bounded pre-key validation lease, never replay an ambiguous key.
struct CreeKeySessionLease {
  bool valid=false;
  std::uint64_t checked=0;
  void reset(){valid=false;}
  void confirm(std::uint64_t now){checked=now;valid=true;}
  bool fresh(std::uint64_t now) const {return valid && now>=checked && now-checked<120;}
};
// Platform-independent policy: modifiers never toggle on a chord or autorepeat.
struct CreeRightShiftTap {
  bool down=false;
  bool armed=false;
  std::uint64_t pressed_at=0;
  void press(bool chord, std::uint64_t now=0) {
    if (!down) { down=true; armed=!chord; pressed_at=now; }
    else if (chord) armed=false;
  }
  void other_key(bool release) { if (!release) armed=false; }
  bool release(bool chord, std::uint64_t now=0) {
    const bool tap=down && armed && !chord && now>=pressed_at && now-pressed_at<500;
    reset(); return tap;
  }
  void reset() { down=false; armed=false; pressed_at=0; }
};
struct CreeTemporaryLanguage {
  int origin=-1;
  bool composed=false;
  bool active() const { return origin>=0; }
  bool toggle(bool current) {
    if (active()) { bool target=origin!=0; reset(); return target; }
    origin=current?1:0; composed=false; return !current;
  }
  bool should_restore(bool idle,bool commit,bool cancel,bool raw_boundary) {
    if (!active()) return false;
    if (!idle) composed=true;
    return idle && (commit||cancel||raw_boundary||composed);
  }
  void reset(){origin=-1;composed=false;}
};
inline bool CreeSameCaret(long l,long t,long r,long b,long pl,long pt,long pr,long pb) {
  return l==pl && t==pt && r==pr && b==pb;
}

// TSF may return an all-zero rectangle with S_OK when text is not visible.
// Zero-width carets and negative virtual-screen coordinates are legitimate.
inline bool CreeValidCaret(long l,long t,long r,long b) {
  return (l||t||r||b) && r>=l && b>=t;
}
struct CreeCandidateVisibility {
  bool position=false, requested=false;
  void reset(){position=false;requested=false;}
  void request(bool show){requested=show;if(!show)position=false;}
  void located(){position=true;}
  bool visible() const{return requested&&position;}
};

// A failed monitor query must not reset an already established scale to 96.
inline unsigned CreeStableDpi(unsigned previous,unsigned queried,bool valid){
  return valid&&queried ? queried : (previous?previous:96);
}

// A transient layout miss is not loss of focus. Retain a confirmed anchor
// only within the current composition, focused view and unchanged viewport.
struct CreeRect {
  long l=0,t=0,r=0,b=0;
  bool operator==(const CreeRect& other) const {
    return CreeSameCaret(l,t,r,b,other.l,other.t,other.r,other.b);
  }
};
struct CreeCaretLease {
  std::uintptr_t view=0, monitor=0;
  CreeRect viewport{}, anchor{};
  bool valid=false, safe_view=false;
  unsigned async_misses=0;
  void reset(){*this=CreeCaretLease{};}
  bool may_hold(std::uintptr_t v,std::uintptr_t m,const CreeRect& bounds) const {
    return valid&&safe_view&&v&&m&&v==view&&m==monitor&&bounds==viewport;
  }
  // One or two incomplete async layout reads can be transient. If layout
  // never recovers, do not keep a stale window indefinitely.
  bool retain_after_async_miss(){return ++async_misses<=2;}
  void confirmed(){async_misses=0;}
};
// At most one asynchronous layout read is outstanding. A newer synchronous
// result or composition boundary retires the previous ticket, even if TSF
// delivers that callback later.
struct CreePositionReads {
  std::uint64_t serial=0,pending=0;
  std::uint64_t begin(){if(pending)return 0;return pending=++serial;}
  bool finish(std::uint64_t id){if(!id||id!=pending)return false;pending=0;return true;}
  void cancel(){pending=0;}
};
inline bool CreeNearCaret(long l,long t,long r,long b,long pl,long pt,long pr,long pb) {
  const auto withinTolerance=[](long a,long z){const auto delta=static_cast<std::int64_t>(a)-z;return delta>=-2&&delta<=2;};
  return withinTolerance(l,pl)&&withinTolerance(t,pt)&&withinTolerance(r,pr)&&withinTolerance(b,pb);
}

struct CreeFrameCounters {
  std::uint64_t shows=0,hides=0,paints=0,moves=0,resizes=0,failures=0;
  bool published=false;
  long x=0,y=0,w=0,h=0;
  void visibility(bool show){if(show)++shows;else ++hides;}
  void frame(bool ok,long nx,long ny,long nw,long nh){
    if(!ok){++failures;return;}
    ++paints;
    if(published){if(x!=nx||y!=ny)++moves;if(w!=nw||h!=nh)++resizes;}
    x=nx;y=ny;w=nw;h=nh;published=true;
  }
};


// TSF may alternate between a narrow caret and the same line's text bounds.
// Always compare with the last ACCEPTED rectangle (never a rolling sample).
// Small changes in line metrics must not move a popup; real line transitions
// or a changed view/monitor/viewport are deliberately outside this policy.
inline bool CreeSameCompositionLine(const CreeRect& accepted,const CreeRect& sample) {
  const auto dx=static_cast<std::int64_t>(sample.l)-accepted.l;
  const auto dy=static_cast<std::int64_t>(sample.t)-accepted.t;
  const auto db=static_cast<std::int64_t>(sample.b)-accepted.b;
  const auto height=static_cast<std::int64_t>(accepted.b)-accepted.t;
  const auto other=static_cast<std::int64_t>(sample.b)-sample.t;
  if(height<=0||other<=0||sample.t>=accepted.b||sample.b<=accepted.t)return false;
  const auto tolerance=height/4<3?3:(height/4>8?8:height/4);
  return dx>=-tolerance&&dx<=tolerance&&dy>=-tolerance&&dy<=tolerance
      &&db>=-2*tolerance&&db<=2*tolerance;
}
// An external preedit may report alternating full-width and collapsed
// rectangles for its first glyph. Only accept that shift on one stable line.
inline bool CreeExternalCaretJitter(const CreeRect& anchor,const CreeRect& sample) {
  const auto height=static_cast<std::int64_t>(anchor.b)-anchor.t;
  const auto dx=static_cast<std::int64_t>(sample.l)-anchor.l;
  if (height<8 || height>200 || dx < -height/2 || dx > height/2) return false;
  const auto shifted=CreeRect{anchor.l,sample.t,anchor.r,sample.b};
  return CreeSameCompositionLine(anchor,shifted);
}
inline long CreeClampPopupAxis(long desired,long lo,long hi) {
  if(hi<lo)return lo;
  return desired<lo?lo:(desired>hi?hi:desired);
}
// Keep the last clamped x when the same composition shrinks, rather than
// bouncing toward the right edge on each Backspace. Grow left only as needed.
struct CreePopupPlacement {
  bool valid=false;
  long x=0;
  CreeRect anchor{}, work{};
  void reset(){*this=CreePopupPlacement{};}
  long horizontal(long desired,long width,const CreeRect& a,const CreeRect& w,bool stable) {
    const long maxX=w.r-width;
    const bool reuse=stable&&valid&&a==anchor&&w==work;
    const long ideal=CreeClampPopupAxis(desired,w.l,maxX);
    const long result=reuse&&x<=ideal?CreeClampPopupAxis(x,w.l,maxX):ideal;
    anchor=a;work=w;x=result;valid=stable;return result;
  }
};
