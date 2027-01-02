# Flycast 2.7 for Windows x64

- [Official release](https://github.com/flyinghead/flycast/releases/tag/v2.7) by flyinghead and contributors, distributed under the GNU GPL. See `LICENSE`.
- [Win64 archive](https://github.com/flyinghead/flycast/releases/download/v2.7/flycast-win64-2.7.zip) SHA-256 `7edf489ba6b3053703a18ce8233767eb71a2d89e4bda0421b312c2167a739161`.
- Unmodified `flycast.exe` SHA-256 `f41c1a4243274caf9a183114bd610407835521a011a48b18326e5e957e6f4e6b`.
- [Upstream source](https://github.com/flyinghead/flycast/archive/refs/tags/v2.7.tar.gz) in `flycast-src-v2.7.tar.gz`, SHA-256 `4899c0c5abd10dd78c5668db8e4a596bf4d541407694e7c198d0452e17d084cc`.

The GitHub source archive omits submodule contents. To fetch the source at `5aa091fde632fb332c8d8c34e280d62dc951954c` with its dependencies, run

```sh
git clone --branch v2.7 --recursive https://github.com/flyinghead/flycast.git
```

See the [build workflow](https://github.com/flyinghead/flycast/blob/v2.7/.github/workflows/c-cpp.yml) and pinned submodule sources below.

| Path | Revision |
| --- | --- |
| core/deps/DreamPicoPort-API | [`e06d9f6c59833fc7bb7f2a33c960614489811ef8`](https://github.com/OrangeFox86/DreamPicoPort-API/tree/e06d9f6c59833fc7bb7f2a33c960614489811ef8) |
| core/deps/SDL | [`00d4f1c2c4ad2dc95d26b18743541f57b1dca56d`](https://github.com/libsdl-org/SDL/tree/00d4f1c2c4ad2dc95d26b18743541f57b1dca56d) |
| core/deps/Spout | [`2110a918e720688f3cb2118302fd153db8745ace`](https://github.com/vkedwardli/Spout2/tree/2110a918e720688f3cb2118302fd153db8745ace) |
| core/deps/Syphon | [`53ec412a78b246c84cedcb4a2a5b92852704d61d`](https://github.com/vkedwardli/Syphon-Framework/tree/53ec412a78b246c84cedcb4a2a5b92852704d61d) |
| core/deps/Vulkan-Headers | [`b5c8f996196ba4aa6d8f97e52b5d3b6e70f7e4e2`](https://github.com/KhronosGroup/Vulkan-Headers/tree/b5c8f996196ba4aa6d8f97e52b5d3b6e70f7e4e2) |
| core/deps/VulkanMemoryAllocator | [`1d8f600fd424278486eade7ed3e877c99f0846b1`](https://github.com/GPUOpen-LibrariesAndSDKs/VulkanMemoryAllocator/tree/1d8f600fd424278486eade7ed3e877c99f0846b1) |
| core/deps/asio | [`d3402006e84efb6114ff93e4f2b8508412ed80d5`](https://github.com/flyinghead/asio/tree/d3402006e84efb6114ff93e4f2b8508412ed80d5) |
| core/deps/breakpad | [`1ab24bcc817ebe629bf77daa53529d02361cb1e9`](https://github.com/flyinghead/mingw-breakpad/tree/1ab24bcc817ebe629bf77daa53529d02361cb1e9) |
| core/deps/discord-rpc | [`c62c34d37cd90b75187a1212e13ce4145bafbdd7`](https://github.com/harmonytf/discord-rpc/tree/c62c34d37cd90b75187a1212e13ce4145bafbdd7) |
| core/deps/freetype | [`0a0221a1347e2f1e07c395263540026e9a0aa7c7`](https://gitlab.freedesktop.org/freetype/freetype/-/tree/0a0221a1347e2f1e07c395263540026e9a0aa7c7) |
| core/deps/gamesdk | [`4ac9952e6a5b3e0846003cb156b4a664178b7549`](https://github.com/flyinghead/gamesdk/tree/4ac9952e6a5b3e0846003cb156b4a664178b7549) |
| core/deps/glslang | [`fc9889c889561c5882e83819dcaffef5ed45529b`](https://github.com/KhronosGroup/glslang/tree/fc9889c889561c5882e83819dcaffef5ed45529b) |
| core/deps/googletest | [`e39786088138f2749d64e9e90e0f9902daa77c40`](https://github.com/google/googletest/tree/e39786088138f2749d64e9e90e0f9902daa77c40) |
| core/deps/libadrenotools | [`8fae8ce254dfc1344527e05301e43f37dea2df80`](https://github.com/bylaws/libadrenotools/tree/8fae8ce254dfc1344527e05301e43f37dea2df80) |
| core/deps/libchdr | [`5f82799f2c8cad1e9cd26d39a0f8d36369a5534b`](https://github.com/flyinghead/libchdr/tree/5f82799f2c8cad1e9cd26d39a0f8d36369a5534b) |
| core/deps/libjuice | [`77daa8befd828046169adbb012d8de928bfdcdd4`](https://github.com/paullouisageneau/libjuice/tree/77daa8befd828046169adbb012d8de928bfdcdd4) |
| core/deps/luabridge | [`5d21e35633a1f87ed08af115b07d3386096f792b`](https://github.com/vinniefalco/LuaBridge/tree/5d21e35633a1f87ed08af115b07d3386096f792b) |
| core/deps/oboe | [`a81bb9f87d4105b84b682685d3bfbb5beca371d1`](https://github.com/google/oboe/tree/a81bb9f87d4105b84b682685d3bfbb5beca371d1) |
| core/deps/rcheevos | [`3106e6d3d274b63c59976cb07dda94a292ab45ca`](https://github.com/RetroAchievements/rcheevos/tree/3106e6d3d274b63c59976cb07dda94a292ab45ca) |
| core/deps/tinygettext | [`41572a67f96013691685a38f0032f3c97aa34f79`](https://github.com/flyinghead/tinygettext/tree/41572a67f96013691685a38f0032f3c97aa34f79) |
| core/deps/websocketpp | [`1b11fd301531e6df35a6107c1e8665b1e77a2d8e`](https://github.com/zaphoyd/websocketpp/tree/1b11fd301531e6df35a6107c1e8665b1e77a2d8e) |
| core/deps/xbyak | [`0d67fd1530016b7c56f3cd74b3fca920f4c3e2b4`](https://github.com/herumi/xbyak/tree/0d67fd1530016b7c56f3cd74b3fca920f4c3e2b4) |
