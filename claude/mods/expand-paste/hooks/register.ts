import type { Register } from 'claude-code'

const FOLDED = /\[Pasted text #\d+(?: \+(\d+) lines?)?\]/g

export const register: Register = on => {
  // 折りたたまれた貼り付けは prompt.edit を通らず、中身も渡されない。
  // 入力欄が変わったあとの prompt.change で気づき、中身はクリップボードから読み直す
  on('prompt.change', { origin: { kind: 'engine' } }, async ($, e, next) => {
    const result = await next(e)
    // カーソルの直前にある折りたたみだけを、いま貼られたものとみなす
    const mark = [...e.text.matchAll(FOLDED)].find(m => m.index + m[0].length === e.cursor)
    if (!mark) return result

    // LC_CTYPE がないと、pbpaste が日本語を ? に変えることがある
    const { exitCode, stdout } = await $.process.run(['pbpaste'], { env: { LC_CTYPE: 'UTF-8' } })
    const text = stdout.replace(/\r\n?/g, '\n')
    // 行数が合わなければ、クリップボードは貼ったものとは別の内容
    if (exitCode !== 0 || !text || text.split('\n').length - 1 !== Number(mark[1] ?? 0)) return result

    // 読んでいる間に打たれた文字を消さない
    if ((await $.prompt.read()).text !== e.text) return result

    const before = e.text.slice(0, mark.index) + text
    await $.prompt.fill({ text: before + e.text.slice(e.cursor), cursor: before.length })
    return result
  })
}
