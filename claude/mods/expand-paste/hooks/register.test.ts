import type { On, PromptChangeOrigin, PromptFillInput } from 'claude-code'
import { expect, test } from 'claude-code/testing'

const lines = (count: number) => Array.from({ length: count }, (_, i) => `${i + 1}行目`).join('\n')

// 入力欄とクリップボードの代わり。入力欄への書き込みを記録して返す
const fake = (on: On, box: string, clipboard: string, exitCode = 0) => {
  const fills: Pick<PromptFillInput, 'text' | 'cursor'>[] = []
  on('prompt.change', (_, e) => ({ text: e.text, cursor: e.cursor }))
  on('prompt.read', () => ({ value: { text: box, cursor: box.length } }))
  on('process.run', () => ({
    value: { exitCode, stdout: clipboard, stderr: '', isStdoutTruncated: false, isStderrTruncated: false },
  }))
  on('prompt.fill', (_, e) => {
    fills.push({ text: e.text, cursor: e.cursor })
    return { isFilled: true, text: e.text, cursor: e.cursor ?? e.text.length }
  })
  return fills
}
const change = (text: string, cursor = text.length, origin: PromptChangeOrigin = { kind: 'engine' }) => ({
  text,
  cursor,
  origin,
})

test('折りたたまれた貼り付けを、前後の文を残して全文に置き換える', async ($, on) => {
  const head = '前 [Pasted text #1 +2 lines]'
  const fills = fake(on, `${head} 後`, lines(3))
  await $.prompt.change(change(`${head} 後`, head.length))
  expect(fills).toEqual([{ text: `前 ${lines(3)} 後`, cursor: `前 ${lines(3)}`.length }])
})

test('改行のない長い1行も置き換える', async ($, on) => {
  const long = 'あ'.repeat(3000)
  const fills = fake(on, '[Pasted text #2]', long)
  await $.prompt.change(change('[Pasted text #2]'))
  expect(fills).toEqual([{ text: long, cursor: long.length }])
})

test('CRLF と CR の改行は LF にそろえる', async ($, on) => {
  const fills = fake(on, '[Pasted text #1 +2 lines]', 'a\r\nb\rc')
  await $.prompt.change(change('[Pasted text #1 +2 lines]'))
  expect(fills).toEqual([{ text: 'a\nb\nc', cursor: 5 }])
})

test('行数が合わなければ、別の内容なので触らない', async ($, on) => {
  const fills = fake(on, '[Pasted text #1 +2 lines]', lines(9))
  await $.prompt.change(change('[Pasted text #1 +2 lines]'))
  expect(fills).toEqual([])
})

test('pbpaste が失敗したら触らない', async ($, on) => {
  const fills = fake(on, '[Pasted text #1 +2 lines]', lines(3), 1)
  await $.prompt.change(change('[Pasted text #1 +2 lines]'))
  expect(fills).toEqual([])
})

test('読んでいる間に入力欄が変わったら触らない', async ($, on) => {
  const fills = fake(on, '[Pasted text #1 +2 lines]x', lines(3))
  await $.prompt.change(change('[Pasted text #1 +2 lines]'))
  expect(fills).toEqual([])
})

test('履歴から呼び戻した折りたたみは触らない', async ($, on) => {
  const text = '[Pasted text #1 +2 lines]'
  const fills = fake(on, text, lines(3))
  await $.prompt.change(change(text, text.length, { kind: 'history' }))
  expect(fills).toEqual([])
})
