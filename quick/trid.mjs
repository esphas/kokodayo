/**
 * koodo 在同步失败的情况下有可能清空 books.json
 * 导致丢失书架
 * 但书籍内容仍在 books 文件夹中，原样存储，只是被更名了导致丢失拓展名
 * 该脚本调用 trid 识别拓展名，并重命名文件
 * 以便重新导入 koodo
 */

import { execSync } from 'child_process'
import fs from 'fs'
import path from 'path'

// 书籍目录
const book_dir = './book'

const files = fs.readdirSync(book_dir)
for (const file of files) {
    if (file.includes('.')) continue
    const filePath = path.join(book_dir, file)
    if (fs.statSync(filePath).isDirectory()) continue

    const result = execSync(`trid ${filePath}`).toString()
    
    const extensions = result.split('\n')
        .map(line => {
            const match = line.match(/\d% \(\.(\w+)[\\)]/)
            return match ? match[1].toLowerCase() : null
        })
        .filter(ext => ext !== null)

    if (extensions.length === 0) {
        console.log(`未找到 ${file} 的拓展名`)
        continue
    }

    const extension = extensions[0]
    const newFilePath = path.join(book_dir, `${file}.${extension}`)
    fs.renameSync(filePath, newFilePath)
    console.log(`重命名 ${filePath} 为 ${newFilePath}`)
}
