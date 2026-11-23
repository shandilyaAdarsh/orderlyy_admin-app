import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/dtos/menu_dto.dart';
import '../data/repositories/menu_items_repository.dart';
import '../network/api_exception.dart';
import 'repository_providers.dart';
import 'branch_context_service.dart';

// ── Menu Items State ──────────────────────────────────────────────────────────
class MenuItemsState {
  final bool isLoading;
  final String? error;
  // Normalized store: itemId -> MenuItemDto
  final Map<String, MenuItemDto> byId;
  final Map<String, bool> branchAvailability;
  final bool isInitialized;

  const MenuItemsState({
    this.isLoading = false,
    this.error,
    this.byId = const {},
    this.branchAvailability = const {},
    this.isInitialized = false,
  });

  bool isItemAvailable(MenuItemDto item) {
    if (branchAvailability.containsKey(item.id)) {
      return branchAvailability[item.id]!;
    }
    return item.isAvailable;
  }

  MenuItemsState copyWith({
    bool? isLoading,
    String? error,
    Map<String, MenuItemDto>? byId,
    Map<String, bool>? branchAvailability,
    bool? isInitialized,
  }) {
    return MenuItemsState(
      isLoading: isLoading ?? this.isLoading,
      error: error, // intentionally overwriting to allow clearing
      byId: byId ?? this.byId,
      branchAvailability: branchAvailability ?? this.branchAvailability,
      isInitialized: isInitialized ?? this.isInitialized,
    );
  }

  // Derived Selectors
  List<MenuItemDto> getItemsForCategory(String categoryId) {
    return byId.values
        .where(
          (item) => item.categoryId == categoryId && item.deletedAt == null,
        )
        .toList();
  }
}

// ── Menu Items Notifier ───────────────────────────────────────────────────────
class MenuItemsNotifier extends StateNotifier<MenuItemsState> {
  final MenuItemsRepository _repository;
  final Ref _ref;

  MenuItemsNotifier(this._repository, this._ref) : super(const MenuItemsState()) {
    _ref.listen(currentBranchProvider, (previous, next) {
      final branch = next.value;
      if (branch != null) {
        loadBranchOverrides(branch.id);
      } else {
        state = state.copyWith(branchAvailability: const {});
      }
    });
  }

  Future<void> loadBranchOverrides(String branchId) async {
    final result = await _repository.getBranchItemOverrides(branchId);
    if (!mounted) return;
    if (result is Success<Map<String, bool>>) {
      state = state.copyWith(branchAvailability: result.value);
    }
  }

  Future<Result<void>> toggleBranchItemAvailability({
    required String branchId,
    required String itemId,
    required bool isAvailable,
  }) async {
    final prevAvailability = Map<String, bool>.from(state.branchAvailability);
    final nextAvailability = Map<String, bool>.from(state.branchAvailability);
    nextAvailability[itemId] = isAvailable;
    state = state.copyWith(branchAvailability: nextAvailability);

    final result = await _repository.setBranchItemVisibility(
      branchId: branchId,
      itemId: itemId,
      isVisible: isAvailable,
    );

    if (result is Failure<void>) {
      state = state.copyWith(branchAvailability: prevAvailability);
    }
    return result;
  }

  /// Loads menu items. For scale, we rely on the repository's pagination logic.
  /// Here we aggregate pages into our normalized store.
  Future<void> loadMenuItems({
    String? categoryId,
    bool forceRefresh = false,
  }) async {
    if (state.isLoading) return;
    if (state.isInitialized && !forceRefresh && categoryId == null) return;

    state = state.copyWith(isLoading: true, error: null);

    final currentBranch = _ref.read(currentBranchProvider).value;
    if (currentBranch != null) {
      loadBranchOverrides(currentBranch.id);
    }

    final result = await _repository.getMenuItems(categoryId: categoryId);
    if (!mounted) return;

    if (result is Success<List<MenuItemDto>>) {
      final newById = forceRefresh
          ? <String, MenuItemDto>{}
          : Map<String, MenuItemDto>.from(state.byId);
      for (final item in result.value) {
        newById[item.id] = item;
      }
      state = state.copyWith(
        isLoading: false,
        byId: newById,
        isInitialized: true,
      );
    } else if (result is Failure<List<MenuItemDto>>) {
      state = state.copyWith(isLoading: false, error: result.error.message);
    }
  }

  Future<Result<MenuItemDto>> createMenuItem(MenuItemDto item) async {
    final result = await _repository.createMenuItem(item);

    if (result is Success<MenuItemDto>) {
      final newItem = result.value;
      final newById = Map<String, MenuItemDto>.from(state.byId);
      newById[newItem.id] = newItem;
      state = state.copyWith(byId: newById);
    }

    return result;
  }

  Future<Result<MenuItemDto>> updateMenuItem(MenuItemDto item) async {
    final result = await _repository.updateMenuItem(item);

    if (result is Success<MenuItemDto>) {
      final updatedItem = result.value;
      final newById = Map<String, MenuItemDto>.from(state.byId);
      newById[updatedItem.id] = updatedItem;
      state = state.copyWith(byId: newById);
    } else if (result is Failure<MenuItemDto>) {
      // Deterministic reload on OCC Conflict
      if (result.error.code == ApiErrorCode.conflict) {
        await loadMenuItems(forceRefresh: true);
      }
    }

    return result;
  }

  Future<Result<void>> deleteMenuItem(String itemId) async {
    final item = state.byId[itemId];
    if (item == null) return Failure(ApiFailure('Menu Item not found locally'));

    final result = await _repository.deleteMenuItem(itemId, item.versionNum);

    if (result is Success<void>) {
      final newById = Map<String, MenuItemDto>.from(state.byId);
      newById.remove(itemId);
      state = state.copyWith(byId: newById);
    } else if (result is Failure<void>) {
      if (result.error.code == ApiErrorCode.conflict) {
        await loadMenuItems(forceRefresh: true);
      }
    }

    return result;
  }

  /// Realtime reconciliation method. Call this when a realtime event is received.
  void reconcileRemoteUpdate(MenuItemDto remoteItem) {
    final newById = Map<String, MenuItemDto>.from(state.byId);
    // Soft deleted items are removed from normalized local state
    // Real tracking happens in backend via deletedAt
    if (remoteItem.deletedAt != null) {
      newById.remove(remoteItem.id);
    } else {
      newById[remoteItem.id] = remoteItem;
    }
    state = state.copyWith(byId: newById);
  }
}

// ── Providers ─────────────────────────────────────────────────────────────────
final menuItemsProvider =
    StateNotifierProvider<MenuItemsNotifier, MenuItemsState>((ref) {
      final repo = ref.watch(menuItemsRepositoryProvider);
      return MenuItemsNotifier(repo, ref)..loadMenuItems();
    });

// Selector for a specific category's items
final categoryItemsProvider = Provider.family<List<MenuItemDto>, String>((
  ref,
  categoryId,
) {
  final state = ref.watch(menuItemsProvider);
  return state.getItemsForCategory(categoryId);
});
