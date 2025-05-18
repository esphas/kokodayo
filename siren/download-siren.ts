import fs from 'fs';
import fetch from 'node-fetch';
import { Downloader } from 'nodejs-file-downloader';
import cliProgress from 'cli-progress';

namespace Siren {
    export type SongInfo = {
        cid: string;
        name: string;
        albumCid: string;
        artists: string[];
    };
    export type Songs = {
        autoplay: string;
        list: SongInfo[];
    }
    export type Album = {
        cid: string;
        name: string;
        intro: string;
        belong: string;
        coverUrl: string;
        coverDeUrl: string;
        songs: SongInfo[];
    };
    export type Song = SongInfo & {
        sourceUrl: string;
        lyricUrl: string | null;
        mvUrl: string | null;
        mvCoverUrl: string | null;
    };
    export type Response<T> = {
        code: number;
        data: T;
    }
    const endpoint = 'https://monster-siren.hypergryph.com/api';
    export async function songs() {
        const response = await fetch(`${endpoint}/songs`);
        const { data, code } = await response.json() as Response<Songs>;
        if (code !== 0) {
            throw new Error(`Failed to fetch songs: ${code}`);
        }
        return data;
    }
    export async function song(cid: string) {
        const response = await fetch(`${endpoint}/song/${cid}`);
        const { data, code } = await response.json() as Response<Song>;
        if (code !== 0) {
            throw new Error(`Failed to fetch song: ${code}`);
        }
        return data;
    }
    export async function album(albumCid: string) {
        const response = await fetch(`${endpoint}/album/${albumCid}/detail`);
        const { data, code } = await response.json() as Response<Album>;
        if (code !== 0) {
            throw new Error(`Failed to fetch album: ${code}`);
        }
        return data;
    }
}

async function downloadAll(dest: string) {
    const songs = (await Siren.songs()).list;
    const albums = songs.map(song => song.albumCid).filter((v, i, self) => self.indexOf(v) === i);

    const downloaded: string[] = [];
    const failed: { cid: string, song: string, url: string }[] = [];

    const multibar = new cliProgress.MultiBar({
        clearOnComplete: false,
        hideCursor: true,
        barCompleteChar: '=',
        barIncompleteChar: ' ',
        format: ' [{bar}] {percentage}% | {desc} {value}/{total} ',
    }, cliProgress.Presets.rect);
    const barSongs = multibar.create(songs.length, 0, { desc: '歌曲总数' });
    const barAlbums = multibar.create(albums.length, 0, { desc: '专辑总数' });

    const downloadSong = async (destPath: string, song: Siren.SongInfo) => {
        const songData = await Siren.song(song.cid);
        const format = ' [{bar}] {percentage}% | 《{desc}》 | 剩余: {remaining}MB | ETA: {eta_formatted} ';
        const barCurrent = multibar.create(100, 0, { desc: songData.name, remaining: 'N/A' }, { format });
        const success = await download(songData.sourceUrl, destPath, songData.name, { bar: barCurrent });
        multibar.remove(barCurrent);
        if (success) {
            downloaded.push(songData.cid);
        } else {
            failed.push({ cid: song.cid, song: songData.name, url: songData.sourceUrl });
        }
    }
    
    for (const album of albums) {
        const albumData = await Siren.album(album);
        const albumName = albumData.name.trim();
        const barAlbum = multibar.create(albumData.songs.length, 0, { desc: `专辑《${albumName}》` });
        const destPath = `${dest}/${albumName.replace(/[\\/:*?"<>|]/g, '_').replace(/\.+$/, '')}`;
        await download(albumData.coverUrl, destPath, 'cover');
        await download(albumData.coverDeUrl, destPath, 'coverDe');
        for (const song of albumData.songs) {
            await downloadSong(destPath, song);
            barAlbum.increment();
            barSongs.increment();
        }
        multibar.remove(barAlbum);
        barAlbums.increment();
    }

    const barSongsV = multibar.create(songs.length, 0, { desc: '验证歌曲总数' });
    for (const song of songs) {
        if (!downloaded.includes(song.cid)) {
            await downloadSong(dest, song);
        }
        barSongsV.increment();
    }

    if (failed.length > 0) {
        fs.writeFileSync(`${dest}/failed-${Date.now()}.json`, JSON.stringify(failed, null, 2));
    }

    multibar.log(`下载完成，共下载 ${songs.length} 首歌曲，${albums.length} 张专辑，${failed.length} 首歌曲下载失败`);
}

async function download(url: string, dest: string, basename: string, options?: { maxAttempts?: number, bar?: cliProgress.SingleBar }) {
    const filename = `${basename}.${url.split('.').pop()}`
        .replace(/[\\/:*?"<>|]/g, '_');
    if (fs.existsSync(`${dest}/${filename}`)) {
        return true;
    }
    const downloader = new Downloader({
        url,
        directory: dest,
        fileName: filename,
        cloneFiles: false,
        maxAttempts: options?.maxAttempts ?? 3,
        onProgress: (percentage, _chunk, remainingBytes) => {
            options?.bar?.update(Number(percentage), { remaining: (remainingBytes/1024/1024).toFixed(2) });
        }
    });
    try {
        await downloader.download();
    } catch (error) {
        return false;
    }
    return true;
}

downloadAll('./塞壬唱片').catch(console.error).finally(() => {
    process.stdin.once('data', () => {
        process.exit(0);
    });
});
