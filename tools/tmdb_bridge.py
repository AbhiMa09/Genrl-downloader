#!/usr/bin/env python3
import http.server
import json
import os
import socketserver
import urllib.parse
import urllib.request

PORT = int(os.environ.get("GENRL_TMDB_MOCK_PORT", "8999"))

class TMDBHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        qs = urllib.parse.parse_qs(parsed.query)
        path = parsed.path

        if path.endswith("/configuration"):
            data = {
                "images": {
                    "base_url": "http://image.tmdb.org/t/p/",
                    "secure_base_url": "https://image.tmdb.org/t/p/",
                    "backdrop_sizes": ["w300", "w780", "w1280", "original"],
                    "poster_sizes": ["w92", "w154", "w185", "w342", "w500", "w780", "original"]
                }
            }
        elif path.endswith("/search/movie"):
            movies = [
                {
                    "id": 8844,
                    "title": "Jumanji",
                    "original_title": "Jumanji",
                    "release_date": "1995-12-15",
                    "overview": "When siblings Judy and Peter discover an enchanted board game that opens the door to a magical world, they unwittingly invite Alan -- an adult who has been trapped inside the game for 26 years -- into their living room.",
                    "poster_path": "/vgpXmVaVyUL7GGiDeiK1mKEKzcX.jpg",
                    "backdrop_path": "/7bXg7Zc0g8sHkU1g3v1q4j1b6d1.jpg"
                },
                {
                    "id": 1234139,
                    "title": "Jailer 2",
                    "original_title": "Jailer 2",
                    "release_date": "2026-08-10",
                    "overview": "When a dangerous syndicate threatens his family, retired jailer Tiger Muthuvel Pandian goes undercover as a driver to battle enemies from the shadows.",
                    "poster_path": "/upwdEyhhYZ7pT2hD535fr2MGfpx.jpg",
                    "backdrop_path": "/uxGoKyTnXylK5M4z1hyyaWbmBV7.jpg"
                },
                {
                    "id": 937020,
                    "title": "Jailer",
                    "original_title": "ஜெயிலர்",
                    "release_date": "2023-08-10",
                    "overview": "Muthuvel Pandian, a retired, stern yet compassionate jailer lives a peaceful life with his family, but trouble knocks his door when his cop son’s tryst with an antique mafia gang goes awry and forces Muthu to step back into a dark world he had voluntarily took a break from.",
                    "poster_path": "/pTmMxAHqX4vsIDE6HPPxOR0Q6TN.jpg",
                    "backdrop_path": "/ownDZBS9ecoPbWjW5V5L8jknGF.jpg"
                }
            ]
            query = qs.get("query", [""])[0].lower()
            if "jailer" in query:
                if "2" in query:
                    matched = [m for m in movies if m["id"] == 1234139]
                else:
                    matched = [m for m in movies if "jailer" in m["title"].lower()]
            elif "jumanji" in query:
                matched = [m for m in movies if m["id"] == 8844]
            else:
                matched = movies
            data = {
                "page": 1,
                "total_pages": 1,
                "total_results": len(matched),
                "results": matched
            }
        elif path.endswith("/movie/8844"):
            data = {
                "id": 8844,
                "title": "Jumanji",
                "original_title": "Jumanji",
                "release_date": "1995-12-15",
                "overview": "When siblings Judy and Peter discover an enchanted board game that opens the door to a magical world, they unwittingly invite Alan -- an adult who has been trapped inside the game for 26 years -- into their living room.",
                "poster_path": "/vgpXmVaVyUL7GGiDeiK1mKEKzcX.jpg",
                "backdrop_path": "/7bXg7Zc0g8sHkU1g3v1q4j1b6d1.jpg",
                "runtime": 104,
                "status": "Released"
            }
        elif path.endswith("/movie/8844/external_ids"):
            data = {
                "id": 8844,
                "imdb_id": "tt0113497",
                "wikidata_id": "Q222939"
            }
        elif path.endswith("/movie/1234139"):
            data = {
                "id": 1234139,
                "title": "Jailer 2",
                "original_title": "Jailer 2",
                "release_date": "2026-08-10",
                "overview": "When a dangerous syndicate threatens his family, retired jailer Tiger Muthuvel Pandian goes undercover as a driver to battle enemies from the shadows.",
                "poster_path": "/upwdEyhhYZ7pT2hD535fr2MGfpx.jpg",
                "backdrop_path": "/uxGoKyTnXylK5M4z1hyyaWbmBV7.jpg",
                "runtime": 165,
                "status": "Planned"
            }
        elif path.endswith("/movie/1234139/external_ids"):
            data = {
                "id": 1234139,
                "imdb_id": "tt31526487",
                "wikidata_id": "Q124317189"
            }
        elif path.endswith("/movie/937020"):
            data = {
                "id": 937020,
                "title": "Jailer",
                "original_title": "ஜெயிலர்",
                "release_date": "2023-08-10",
                "overview": "Muthuvel Pandian, a retired, stern yet compassionate jailer lives a peaceful life with his family, but trouble knocks his door when his cop son’s tryst with an antique mafia gang goes awry and forces Muthu to step back into a dark world he had voluntarily took a break from.",
                "poster_path": "/pTmMxAHqX4vsIDE6HPPxOR0Q6TN.jpg",
                "backdrop_path": "/ownDZBS9ecoPbWjW5V5L8jknGF.jpg",
                "runtime": 168,
                "status": "Released"
            }
        elif path.endswith("/movie/937020/external_ids"):
            data = {
                "id": 937020,
                "imdb_id": "tt11663228",
                "wikidata_id": "Q112683939"
            }
        elif path.endswith("/search/tv"):
            results = [
                {
                    "id": 213713,
                    "name": "My Demon",
                    "original_name": "마이 데몬",
                    "first_air_date": "2023-11-24",
                    "overview": "A pitiless demon becomes powerless after getting entangled with an icy heiress, who may hold the key to his lost abilities -- and his heart.",
                    "poster_path": "/xBnscv5BrJREKVSvh0le61y4KDk.jpg",
                    "backdrop_path": "/9bA3B9aA1C2d3e4f5g6h7i8j9k.jpg"
                },
                {
                    "id": 129888,
                    "name": "Twenty Five Twenty One",
                    "original_name": "스물다섯 스물하나",
                    "first_air_date": "2022-02-12",
                    "overview": "In a time when dreams seem out of reach, a teen fencer pursues big ambitions and meets a hardworking young man who seeks to rebuild his life.",
                    "poster_path": "/yCQFnmYhYf7XALMka2EoBRAFmPO.jpg",
                    "backdrop_path": "/2Yr8QxputyVoWPSTbXCUkP3aalm.jpg"
                }
            ]
            query = qs.get("query", [""])[0].lower()
            if "twenty" in query or "25" in query:
                matched = [r for r in results if r["id"] == 129888]
            elif "demon" in query:
                matched = [r for r in results if r["id"] == 213713]
            else:
                matched = results
            data = {
                "page": 1,
                "total_pages": 1,
                "total_results": len(matched),
                "results": matched
            }
        elif path.endswith("/tv/213713"):
            data = {
                "id": 213713,
                "name": "My Demon",
                "original_name": "마이 데몬",
                "first_air_date": "2023-11-24",
                "overview": "A pitiless demon becomes powerless after getting entangled with an icy heiress, who may hold the key to his lost abilities -- and his heart.",
                "poster_path": "/xBnscv5BrJREKVSvh0le61y4KDk.jpg",
                "backdrop_path": "/9bA3B9aA1C2d3e4f5g6h7i8j9k.jpg",
                "number_of_seasons": 1,
                "number_of_episodes": 16,
                "status": "Ended",
                "seasons": [
                    {
                        "id": 1,
                        "season_number": 1,
                        "episode_count": 16,
                        "name": "Season 1"
                    }
                ]
            }
        elif path.endswith("/tv/213713/season/1"):
            episodes = []
            for ep_num in range(1, 17):
                episodes.append({
                    "id": 5000000 + ep_num,
                    "name": f"Episode {ep_num}",
                    "overview": f"My Demon Episode {ep_num}",
                    "season_number": 1,
                    "episode_number": ep_num,
                    "air_date": "2023-11-24"
                })
            data = {
                "id": 1,
                "season_number": 1,
                "episodes": episodes
            }
        elif path.endswith("/tv/213713/external_ids"):
            data = {
                "id": 213713,
                "imdb_id": "tt29415848",
                "tvdb_id": 439062
            }
        elif path.endswith("/tv/129888"):
            data = {
                "id": 129888,
                "name": "Twenty Five Twenty One",
                "original_name": "스물다섯 스물하나",
                "first_air_date": "2022-02-12",
                "overview": "In a time when dreams seem out of reach, a teen fencer pursues big ambitions and meets a hardworking young man who seeks to rebuild his life.",
                "poster_path": "/yCQFnmYhYf7XALMka2EoBRAFmPO.jpg",
                "backdrop_path": "/2Yr8QxputyVoWPSTbXCUkP3aalm.jpg",
                "number_of_seasons": 1,
                "number_of_episodes": 16,
                "status": "Ended",
                "seasons": [
                    {
                        "id": 2,
                        "season_number": 1,
                        "episode_count": 16,
                        "name": "Season 1"
                    }
                ]
            }
        elif path.endswith("/tv/129888/season/1"):
            episodes = []
            for ep_num in range(1, 17):
                episodes.append({
                    "id": 6000000 + ep_num,
                    "name": f"Episode {ep_num}",
                    "overview": f"Twenty Five Twenty One Episode {ep_num}",
                    "season_number": 1,
                    "episode_number": ep_num,
                    "air_date": "2022-02-12"
                })
            data = {
                "id": 2,
                "season_number": 1,
                "episodes": episodes
            }
        elif path.endswith("/tv/129888/external_ids"):
            data = {
                "id": 129888,
                "imdb_id": "tt17478064",
                "tvdb_id": 409951
            }
        else:
            self.send_response(404)
            self.end_headers()
            return

        body = json.dumps(data).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

if __name__ == "__main__":
    socketserver.TCPServer.allow_reuse_address = True
    with socketserver.TCPServer(("127.0.0.1", PORT), TMDBHandler) as httpd:
        print(f"TMDB bridge listening on http://127.0.0.1:{PORT}")
        httpd.serve_forever()
