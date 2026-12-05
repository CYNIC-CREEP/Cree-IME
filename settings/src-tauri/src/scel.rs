//! Independent bounded parser for the two documented SCEL layouts.
//! Format reference: https://github.com/lewangdev/scel2txt (README).
use std::collections::BTreeMap;
fn take<'a>(b:&'a [u8],p:&mut usize,n:usize)->Result<&'a [u8],String>{
 let end=p.checked_add(n).ok_or("SCEL 长度溢出")?;
 let s=b.get(*p..end).ok_or("SCEL 文件截断")?;*p=end;Ok(s)
}
fn u16le(b:&[u8],p:&mut usize)->Result<usize,String>{let s=take(b,p,2)?;Ok(u16::from_le_bytes([s[0],s[1]]) as usize)}
fn utf16(b:&[u8])->Result<String,String>{
 if b.len()%2!=0{return Err("SCEL UTF-16 长度无效".into())}
 String::from_utf16(&b.chunks_exact(2).map(|x|u16::from_le_bytes([x[0],x[1]])).collect::<Vec<_>>()).map_err(|_|"SCEL UTF-16 无效".into())
}
pub fn decode(b:&[u8])->Result<String,String>{
 if b.len()>24*1024*1024||b.get(..4)!=Some(&[0x40,0x15,0,0][..]){return Err("无效或过大的 SCEL 文件".into())}
 let end=match b.get(4){Some(0x44)=>0x2628,Some(0x45)=>0x26c4,_=>return Err("不支持的 SCEL 版本".into())};
 let table=b.get(..end).ok_or("SCEL 拼音表截断")?;
 let mut p=0x1544;let mut map=BTreeMap::new();
 while p<end{
   if table[p..].iter().all(|&x|x==0){break}
   let id=u16le(table,&mut p)?;let n=u16le(table,&mut p)?;
   if n==0||n>24{return Err("SCEL 拼音长度无效".into())}
   let s=utf16(take(table,&mut p,n)?)?;
   if !s.chars().all(|c|c.is_ascii_lowercase()||c=='ü')||map.insert(id,s).is_some(){return Err("SCEL 拼音表无效".into())}
 }
 if map.is_empty(){return Err("SCEL 拼音表为空".into())}
 p=end;let mut out=String::new();let mut count=0usize;let mut skipped=0usize;
 while p<b.len(){
  if b[p..].iter().take(4).all(|&x|x==0)&&b[p..].iter().all(|&x|x==0){break}
  let same=u16le(b,&mut p)?;let n=u16le(b,&mut p)?;
  if same==0||n==0||n%2!=0||n>64{return Err("SCEL 词组索引无效".into())}
  let mut codes=Vec::new();
  for _ in 0..n/2{let id=u16le(b,&mut p)?;codes.push(map.get(&id).ok_or("SCEL 拼音索引不存在")?.as_str());}
  let code=codes.join(" ");
  for _ in 0..same{
   let n=u16le(b,&mut p)?;let word=utf16(take(b,&mut p,n)?)?;
   let n=u16le(b,&mut p)?;let _extension=take(b,&mut p,n)?;
   count+=1;if count>120_000{return Err("SCEL 超过单库 120000 条上限".into())}
   if word.chars().count()!=codes.len()||!word.chars().all(|c|matches!(c as u32,0x3400..=0x4dbf|0x4e00..=0x9fff|0x20000..=0x2fa1f)){skipped+=1;continue}
   // SCEL extension semantics are not a calibrated Rime frequency.
   out.push_str(&format!("{word}\t{code}\t100\n"));
   if out.len()>24*1024*1024{return Err("转换后的词库过大".into())}
  }
 }
 if out.is_empty(){return Err("SCEL 没有可导入的全拼汉字词条".into())}
 Ok(format!("# SCEL: {count} 条记录，跳过 {skipped} 条非全拼汉字记录；统一初始权重 100。\n{out}"))
}
#[cfg(test)]
mod tests{
 use super::*;
 fn put(v:&mut Vec<u8>,n:u16){v.extend(n.to_le_bytes())}
 fn text(v:&mut Vec<u8>,s:&str){let a=s.encode_utf16().collect::<Vec<_>>();put(v,(a.len()*2) as u16);for c in a{put(v,c)}}
 fn fixture(mask:u8)->Vec<u8>{let mut v=vec![0;0x1544];v[..5].copy_from_slice(&[0x40,0x15,0,0,mask]);put(&mut v,0);text(&mut v,"ni");put(&mut v,1);text(&mut v,"hao");v.resize(if mask==0x44{0x2628}else{0x26c4},0);put(&mut v,1);put(&mut v,4);put(&mut v,0);put(&mut v,1);text(&mut v,"你好");put(&mut v,10);v.extend([0;10]);v}
 #[test]fn layouts_and_truncation(){for mask in [0x44,0x45]{let mut b=fixture(mask);assert!(decode(&b).unwrap().contains("你好\tni hao\t100"));b.pop();assert!(decode(&b).is_err());}assert!(decode(b"garbage").is_err())}
}
