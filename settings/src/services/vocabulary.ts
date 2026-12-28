// Normalize search only. Never rewrite a stored spelling or the original weight.
export function plainCode(s:string):string {
  return s.toLowerCase().replace(/[üǖǘǚǜ]/g,'v').normalize('NFD').replace(/[\u0300-\u036f\s']/g,'')
}
export function wordMatches(word:{word:string,code:string},query:string,code:string):boolean {
  return word.word.includes(query)||word.code.includes(query)||(!!code&&plainCode(word.code).includes(code))
}
