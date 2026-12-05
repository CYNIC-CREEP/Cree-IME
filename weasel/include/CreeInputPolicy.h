#pragma once
// Platform-independent policy: modifiers never toggle on a chord or autorepeat.
struct CreeRightShiftTap {
  bool down=false;
  bool armed=false;
  void press(bool chord) {
    if (!down) { down=true; armed=!chord; }
    else if (chord) armed=false;
  }
  void other_key(bool release) { if (!release) armed=false; }
  bool release(bool chord) {
    const bool tap=down && armed && !chord;
    reset(); return tap;
  }
  void reset() { down=false; armed=false; }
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
