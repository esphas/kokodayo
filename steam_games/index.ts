import fs from 'fs';
import fetch from 'node-fetch';
import dotenv from 'dotenv';
import { HttpsProxyAgent } from 'https-proxy-agent';

dotenv.config();

// https://developer.valvesoftware.com/wiki/Steam_Web_API
namespace SteamGames {

  const base_endpoint = "https://api.steampowered.com";
  export type Game = {
    appid: number;
    name: string;
    playtime_2weeks: number;
    playtime_forever: number;
    img_icon_url: string;
    img_logo_url: string;
  }

  export namespace IPlayerService {
    
    const endpoint = `${base_endpoint}/IPlayerService`;

    export type GetOwnedGamesParams = { 
      steamid: string;
      include_appinfo?: boolean;
      include_played_free_games?: boolean;
      format?: "json" | "xml" | "vdf";
      appids_filter?: number[];
    }
    export type GetOwnedGamesResponse = {
      game_count: number;
      games: Game[];
    }
    export async function GetOwnedGames(apiKey: string, {
      steamid,
      include_appinfo = true,
      include_played_free_games = true,
      appids_filter = [],
    }: GetOwnedGamesParams): Promise<GetOwnedGamesResponse> {
      const params = {
        key: apiKey,
        steamid,
        include_appinfo,
        include_played_free_games,
        appids_filter,
      }
      const paramString = new URLSearchParams([
        ["key", apiKey],
        ["format", "json"],
        ["input_json", JSON.stringify(params)],
      ]).toString();
      const url = `${endpoint}/GetOwnedGames/v0001/?${paramString}`;
      const init: { agent?: any } = {};
      const proxy = process.env.PROXY;
      if (proxy) {
        const agent = new HttpsProxyAgent(proxy);
        init.agent = agent;
      }
      try {
        const res = await fetch(url, init);
        console.log(res);
        const res_1 = res;
        const data = await res_1.json();
        return (data as unknown as { response: GetOwnedGamesResponse; }).response;
      } catch (error) {
        console.error(`获取游戏列表失败: ${(error as Error).message}`);
        return {
          game_count: 0,
          games: [],
        };
      }
    }
  }
}


// 主程序
async function main() {
  const API_KEY = process.env.STEAM_API_KEY;
  const STEAM_ID = process.env.STEAM_ID;

  if (!API_KEY || !STEAM_ID) {
    console.error('请配置 STEAM_API_KEY 和 STEAM_ID');
    return;
  }

    const steamid = STEAM_ID;

    const games = await SteamGames.IPlayerService.GetOwnedGames(API_KEY, {
      steamid,
    });
    
    console.log(`找到 ${games.game_count} 款游戏:`);
    console.log('-'.repeat(60));
    
    fs.writeFileSync('output.txt', games.games
      .sort((a, b) => b.playtime_forever - a.playtime_forever)
      .map(game => {
        const hours = Math.floor(game.playtime_forever / 60);
        const minutes = game.playtime_forever % 60;
        const info = [
          `AppID: ${game.appid}`.padEnd(20), 
          `总时长: ${hours}小时${minutes}分钟`.padEnd(20),
          game.name,
        ].join(' | ');
        console.log(info);
        return info;
      })
      .join('\n'));
}

main();