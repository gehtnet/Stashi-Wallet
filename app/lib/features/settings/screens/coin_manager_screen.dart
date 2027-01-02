import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/arb_text_localizer.dart';
import '../../../core/providers/wallet_providers.dart';
import '../../../core/swaps/kdf_swap_engine.dart';
import '../../../core/swaps/swap_providers.dart';

typedef _ConfiguredCoin = ({String ticker, bool enabled});

class CoinManagerScreen extends ConsumerStatefulWidget {
  const CoinManagerScreen({super.key});

  @override
  ConsumerState<CoinManagerScreen> createState() => _CoinManagerScreenState();
}

class _CoinManagerScreenState extends ConsumerState<CoinManagerScreen> {
  Future<List<_ConfiguredCoin>>? _coinsFuture;
  Stream<Object?>? _activation;
  String? _activationTicker;
  String? _loadedWalletId;
  String _coinQuery = '';
  bool _coinSelected = false;

  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _goBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final walletId = ref.watch(activeWalletProvider);

    if (walletId == null) {
      _loadedWalletId = null;
      _coinsFuture = null;

      return Scaffold(
        appBar: AppBar(
          title: Text('Coin Manager'.tr),
          leading: IconButton(
            tooltip: 'Back'.tr,
            icon: const Icon(Icons.arrow_back),
            onPressed: () => _goBack(context),
          ),
        ),
        body: Center(child: Text('No active wallet.'.tr)),
      );
    }

    final engine = ref.read(kdfSwapEngineProvider);

    if (_loadedWalletId != walletId) {
      _loadedWalletId = walletId;
      _coinsFuture = _loadCoins(engine, walletId);
      _activation = null;
      _activationTicker = null;
      _coinQuery = '';
      _coinSelected = false;
      _searchController.clear();
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Coin Manager'.tr),
        leading: IconButton(
          tooltip: 'Back'.tr,
          icon: const Icon(Icons.arrow_back),
          onPressed: () => _goBack(context),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh'.tr,
            onPressed: () {
              setState(() {
                _coinsFuture = _loadCoins(engine, walletId);
              });
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_activation != null)
            StreamBuilder<Object?>(
              key: ValueKey(_activationTicker),
              stream: _activation,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return ListTile(title: Text('Activation failed'.tr));
                }

                if (snapshot.connectionState == ConnectionState.done) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _activation != null) {
                      setState(() {
                        _activation = null;
                        _activationTicker = null;
                        _coinsFuture = _loadCoins(engine, walletId);
                      });
                    }
                  });

                  return ListTile(title: Text('Activation complete'.tr));
                }

                return ListTile(
                  title: Text('Activating coin'.tr),
                  subtitle: Text(_activationTicker ?? 'Starting…'.tr),
                );
              },
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'Search coins'.tr,
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
              ),
              onChanged: (value) {
                setState(() {
                  _coinQuery = value.trim().toLowerCase();
                  _coinSelected = false;
                });
              },
            ),
          ),
          Expanded(
            child: FutureBuilder<List<_ConfiguredCoin>>(
              future: _coinsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return Center(child: Text('Could not load coins'.tr));
                }

                final coins = snapshot.data ?? const <_ConfiguredCoin>[];

                if (coins.isEmpty) {
                  return Center(child: Text('No configured coins found.'.tr));
                }

                final filteredCoins = coins.where((coin) {
                  final ticker = coin.ticker.toLowerCase();

                  if (_coinSelected) {
                    return ticker == _coinQuery;
                  }

                  return ticker.startsWith(_coinQuery);
                }).toList(growable: false);

                if (filteredCoins.isEmpty) {
                  return Center(child: Text('No matching coins found.'.tr));
                }

                return ListView.builder(
                  itemCount: filteredCoins.length,
                  itemBuilder: (context, index) {
                    final entry = filteredCoins[index];

                    return ListTile(
                      title: Text(entry.ticker),
                      subtitle: Text(
                        entry.enabled ? 'Enabled'.tr : 'Not enabled'.tr,
                      ),
                      onTap: () {
                        setState(() {
                          _searchController.text = entry.ticker;
                          _searchController.selection =
                              TextSelection.collapsed(
                            offset: _searchController.text.length,
                          );
                          _coinQuery = entry.ticker.toLowerCase();
                          _coinSelected = true;
                        });
                      },
                      trailing: entry.enabled
                          ? const Icon(Icons.check_circle_outline)
                          : TextButton(
                              onPressed: _activation == null
                                  ? () {
                                      setState(() {
                                        _activationTicker = entry.ticker;
                                        _activation = engine
                                            .activateConfiguredCoin(
                                          walletId,
                                          entry.ticker,
                                        );
                                      });
                                    }
                                  : null,
                              child: Text('Activate'.tr),
                            ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<List<_ConfiguredCoin>> _loadCoins(
    KdfSwapEngine engine,
    String walletId,
  ) async {
    final entries = await engine.getConfiguredCoins(walletId);

    return entries
        .map((entry) => (ticker: entry.asset.id.id, enabled: entry.enabled))
        .toList(growable: false);
  }
}
