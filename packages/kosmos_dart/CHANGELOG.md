## 0.2.0

> Note: This release has breaking changes.

 - **FEAT**(kosmos-dart): let a guardian approve vault withdrawals. ([a9cec9c0](https://github.com/maxiggle/nowt/commit/a9cec9c04d99672265af2c57864813c13dc354f9))
 - **DOCS**(repo): call the project nowt. ([a1795748](https://github.com/maxiggle/nowt/commit/a17957482678b0255772f7a548d7a8e98bf85c4f))
 - **BREAKING** **REFACTOR**(repo): rename gno_dart to kosmos_dart. ([5f3bb830](https://github.com/maxiggle/nowt/commit/5f3bb8309f13346d27d8c72d342f6a82789957ab))
 - **BREAKING** **FEAT**(kosmos-dart): read a vault's daily limit. ([6246a318](https://github.com/maxiggle/nowt/commit/6246a3187454e8b9317c8c247019ce204e97e573))

## 0.1.2

 - **FIX**(kosmos-dart): reject gnot amounts too large for an int. ([34adae61](https://github.com/maxiggle/gnowt/commit/34adae612ef1633a358803b0f8341af34cc4e8b7))

## 0.1.1

 - **FIX**(kosmos-dart): stop waiting for a node that never answers. ([3d898327](https://github.com/maxiggle/gnowt/commit/3d898327959569755373eaaff530cb7bd83fb50c))
 - **FEAT**(kosmos-dart): pay for http resources with x402. ([0a520413](https://github.com/maxiggle/gnowt/commit/0a520413d30824cec469500e59ddca353b9d753c))
 - **FEAT**(kosmos-dart): compute a transaction's hash from its bytes. ([cf3b9b19](https://github.com/maxiggle/gnowt/commit/cf3b9b19b69c74911c259e8f68a69d54dc48dc8b))

## 0.1.0

> Note: This release has breaking changes.

 - **REFACTOR**(kosmos-dart): extract abci query handling from fetchaccount. ([28842c6b](https://github.com/maxiggle/gnowt/commit/28842c6bd02b1bcaeaabab9c238f6b2ded1eea53))
 - **FIX**(kosmos-dart): return the hash when resubmitting a held transaction. ([6abbcf94](https://github.com/maxiggle/gnowt/commit/6abbcf94872dc1c652cad66f0fbbd8e1c8a2b6b3))
 - **FEAT**(kosmos-dart): estimate funded transactions. ([1db76567](https://github.com/maxiggle/gnowt/commit/1db765675440d20e237e7cb67fe5b95d2b964e8f))
 - **FEAT**(kosmos-dart): read and call the vault realm. ([3db3761b](https://github.com/maxiggle/gnowt/commit/3db3761bb155029bb2c496370d7daa3db88b5a71))
 - **FEAT**(kosmos-dart): cap the storage deposit of realm calls. ([5506ec23](https://github.com/maxiggle/gnowt/commit/5506ec23bf5fe5d1e2ef66f1593496938e449143))
 - **FEAT**(kosmos-dart): build grc20 token transfers. ([26947de1](https://github.com/maxiggle/gnowt/commit/26947de1ab2090817fa2e971efe55bba252ce532))
 - **FEAT**(kosmos-dart): read grc20 tokens through the registry. ([94870666](https://github.com/maxiggle/gnowt/commit/94870666b08400ee6e7686983480013d19343d10))
 - **FEAT**(kosmos-dart): format and parse token amounts by their decimals. ([8121d5f4](https://github.com/maxiggle/gnowt/commit/8121d5f44cc6448dd8a2f4043266cfc5969eb459))
 - **FEAT**(kosmos-dart): estimate transaction fees. ([09c540aa](https://github.com/maxiggle/gnowt/commit/09c540aa82413df04346a49a14b3521b3b79a8ab))
 - **FEAT**(kosmos-dart): simulate transactions without signing. ([d6a7b843](https://github.com/maxiggle/gnowt/commit/d6a7b84309874c902a650da6d1f40a0e9856fbf5))
 - **FEAT**(kosmos-dart): fetch the chain's gas price. ([253b6219](https://github.com/maxiggle/gnowt/commit/253b6219e4993554eeab57cc3e8b923999377f6a))
 - **FEAT**(kosmos-dart): give rejected transactions a readable reason. ([fa36b5e1](https://github.com/maxiggle/gnowt/commit/fa36b5e19a40858c8353eb9c490cd72708eac122))
 - **FEAT**(kosmos-dart): generate bip-39 recovery phrases for new wallets. ([99b0b686](https://github.com/maxiggle/gnowt/commit/99b0b686689228ab51221e7a1766eaf9f7201b6a))
 - **FEAT**(kosmos-dart): submit transactions without waiting for a block. ([d8aef2c0](https://github.com/maxiggle/gnowt/commit/d8aef2c061434f549ebffdabca70c5fcf8ed1673))
 - **FEAT**(kosmos-dart): look up transactions by hash. ([51947e52](https://github.com/maxiggle/gnowt/commit/51947e527f0c443fb0430e158a99ea8cbb27658f))
 - **FEAT**(kosmos-dart): fetch node status. ([deaf8b65](https://github.com/maxiggle/gnowt/commit/deaf8b65822b1d512a1f8821068c3a74cd023f12))
 - **FEAT**(kosmos-dart): query realms without a transaction. ([95b0e37b](https://github.com/maxiggle/gnowt/commit/95b0e37b263cf72ebe942c484fadf5846ea73a39))
 - **FEAT**(kosmos-dart): fetch account balances. ([1eab1b10](https://github.com/maxiggle/gnowt/commit/1eab1b10ccc7bd859b56749224891e3b6e79d8e8))
 - **FEAT**(kosmos-dart): convert between gnot and ugnot. ([19285576](https://github.com/maxiggle/gnowt/commit/192855763a99f25a6b88aef1ac2222bee0882494))
 - **FEAT**(kosmos-dart): validate and decode gno.land addresses. ([eefc1384](https://github.com/maxiggle/gnowt/commit/eefc1384586f5ccac5651d1733a1a75b91cba5b4))
 - **FEAT**(kosmos-dart): validate recovery phrases against bip-39. ([13593f03](https://github.com/maxiggle/gnowt/commit/13593f03b793188ee5c0c8a434f79a1360b2d224))
 - **FEAT**(kosmos-dart): add rpc client for accounts and broadcast. ([ad1229e8](https://github.com/maxiggle/gnowt/commit/ad1229e81c4487a216716a4fcdc49d2a50ec1b39))
 - **FEAT**(kosmos-dart): sign transactions and encode them in amino binary. ([848a5955](https://github.com/maxiggle/gnowt/commit/848a5955ca74dfb29bbf82037872f5154d6bf7ff))
 - **FEAT**(kosmos-dart): add transactionsigner interface for app-held keys. ([c08b5527](https://github.com/maxiggle/gnowt/commit/c08b55272c5a3603695185ac86f7c432409eaefa))
 - **FEAT**(kosmos-dart): sign transactions with secp256k1. ([d1fe9bf6](https://github.com/maxiggle/gnowt/commit/d1fe9bf6483e83d49ac4db7bd1a4e90dc806164d))
 - **FEAT**(kosmos-dart): build gnokey sign bytes for msgsend and msgcall. ([1da98ca9](https://github.com/maxiggle/gnowt/commit/1da98ca9d7fde9da04380b98b01e7f8975def4de))
 - **FEAT**(kosmos-dart): derive secp256k1 keys from a mnemonic. ([7f9525ff](https://github.com/maxiggle/gnowt/commit/7f9525ff2d3ca2be3a92d8afbf6ceb81bec07bb9))
 - **FEAT**(kosmos-dart): derive account address from public key. ([c6182584](https://github.com/maxiggle/gnowt/commit/c618258428b7fb178d9e9f23d14b5f74e97a0194))
 - **DOCS**(kosmos-dart): add runnable read, send and realm call examples. ([4b6652f1](https://github.com/maxiggle/gnowt/commit/4b6652f184fe31ea721ccdc6ee1d2195450a215a))
 - **DOCS**(kosmos-dart): show the wallet kit calls in the readme. ([1e731c27](https://github.com/maxiggle/gnowt/commit/1e731c273b88900caaa2db6b5ef94c78f91f2cbe))
 - **BREAKING** **FEAT**(kosmos-dart): leave the realm parameter out of realm functions. ([b137fe22](https://github.com/maxiggle/gnowt/commit/b137fe228f5f916b6f7d03b9374ceeff57c437f0))

