# MVVM Architecture

This project follows **MVVM** (Model – View – ViewModel) for features.

## Per-feature structure

Each feature under `lib/features/<feature_name>/` should use:

```
features/<feature_name>/
├── data/              # API clients, repositories (optional)
├── models/             # Data classes, DTOs (Model)
├── view/               # Screens and page widgets only (View)
├── view_models/        # State + business logic, Riverpod providers (ViewModel)
├── providers/          # Optional: shared feature-wide providers only
├── config/             # Feature-specific config (optional)
└── widgets/            # Feature-specific reusable widgets (optional)
```

## Responsibilities

| Layer      | Folder        | Responsibility |
|-----------|----------------|-----------------|
| **Model** | `models/`      | Data classes, API response models, domain entities. No logic. |
| **View**  | `view/`        | UI only. Renders from ViewModel state, calls ViewModel actions. Minimal logic (e.g. controllers for text fields). |
| **ViewModel** | `view_models/` | State, validation, business logic. Exposed via Riverpod (StateNotifier/Notifier/Provider). Calls session/data layer. |

## Conventions

- **View**: Use `ref.watch(xxxViewModelProvider)` and `ref.read(xxxViewModelProvider.notifier)` (or equivalent). Do not put validation or session-update logic in the View.
- **ViewModel**: One file per screen (or flow) when it has meaningful state, e.g. `before_face_analysis_view_model.dart` with state class + Notifier + provider.
- **Shared state** (e.g. face analysis result, session): Can live in `core/providers/` or feature `providers/` and be used by ViewModels.
- **Data**: API clients in `data/`; ViewModels or repositories call them.

## Naming

- View: `*_screen.dart` (e.g. `before_face_analysis_screen.dart`).
- ViewModel: `*_view_model.dart` (e.g. `before_face_analysis_view_model.dart`) with provider `xxxViewModelProvider` or `xxxProvider` in the same file.
