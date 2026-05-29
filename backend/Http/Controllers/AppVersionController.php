<?php
// app/Http/Controllers/AppVersionController.php

namespace App\Http\Controllers;

use App\Models\AppVersion;
use Illuminate\Http\Request;
use Illuminate\Support\Arr;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Validator;

class AppVersionController extends Controller
{
    /**
     * Check if update/maintenance is available
     * POST /api/check-version
     */
    public function checkVersion(Request $request)
    {
        $payload = $this->normalizeCheckVersionPayload($request);

        Validator::make($payload, [
            'current_version' => 'required|string',
            'build_number' => 'required|string',
            'platform' => 'required|in:ios,android',
        ])->validate();

        $currentVersion = $payload['current_version'];
        $buildNumber = $payload['build_number'];
        $platform = $payload['platform'];
        $language = $this->resolveLanguage($request);

        $latestVersion = AppVersion::getLatestVersion($platform);

        if (!$latestVersion) {
            return response()->json([
                'success' => true,
                'update_available' => false,
                'maintenance_mode' => false,
                'maintenance_bypass_version' => '',
                'maintenance_bypass_build_number' => '',
                'maintenance_bypass_allowed' => false,
                'maintenance_message' => '',
            ]);
        }

        $maintenanceBypassVersion = $latestVersion->maintenance_bypass_version ?? '';
        $maintenanceBypassBuildNumber = $latestVersion->maintenance_bypass_build_number ?? '';

        $maintenanceBypassAllowed =
            (!empty($maintenanceBypassVersion) && $maintenanceBypassVersion === $currentVersion) ||
            (!empty($maintenanceBypassBuildNumber) && $maintenanceBypassBuildNumber === $buildNumber);

        $updateAvailable = version_compare($latestVersion->version, $currentVersion, '>');
        $localizedMaintenanceMessage = $this->resolveMaintenanceMessage($latestVersion, $language);

        return response()->json([
            'success' => true,

            'maintenance_mode' => (bool) ($latestVersion->maintenance_mode ?? false),
            'maintenance_bypass_version' => $maintenanceBypassVersion,
            'maintenance_bypass_build_number' => $maintenanceBypassBuildNumber,
            'maintenance_bypass_allowed' => $maintenanceBypassAllowed,
            'maintenance_message' => $localizedMaintenanceMessage,

            'update_available' => $updateAvailable,
            'latest_version' => $latestVersion->version,
            'force_update' => $updateAvailable ? (bool) $latestVersion->force_update : false,
            'update_url' => $updateAvailable ? $latestVersion->update_url : '',
            'release_notes' => $updateAvailable ? ($latestVersion->release_notes ?? '') : '',
        ]);
    }

    /**
     * Get all versions (for admin dashboard)
     * GET /api/admin/versions
     */
    public function index()
    {
        $versions = AppVersion::with('maintenanceMessageTranslations:id,app_version_id,language,message')
            ->orderBy('created_at', 'desc')
            ->get()
            ->map(function (AppVersion $version) {
                $translations = $version->maintenanceMessageTranslations
                    ->pluck('message', 'language');

                $version->setAttribute('maintenance_message_translations', [
                    'ar' => (string) ($translations->get('ar') ?? ''),
                    'en' => (string) ($translations->get('en') ?? ''),
                    'fr' => (string) ($translations->get('fr') ?? ''),
                ]);

                $version->setAttribute(
                    'maintenance_message',
                    (string) ($translations->get('ar') ?? $translations->first() ?? '')
                );

                return $version;
            });

        return response()->json([
            'success' => true,
            'data' => $versions,
        ]);
    }

    /**
     * Create new version (from admin dashboard)
     * POST /api/admin/versions
     */
    public function store(Request $request)
    {
        $validated = $request->validate([
            'platform' => 'required|in:ios,android',
            'version' => 'required|string',
            'build_number' => 'required|string',
            'force_update' => 'boolean',
            'release_notes' => 'nullable|string',
            'update_url' => 'required|url',

            'maintenance_mode' => 'boolean',
            'maintenance_bypass_version' => 'nullable|string',
            'maintenance_bypass_build_number' => 'nullable|string',
            'maintenance_message_translations' => 'nullable|array',
            'maintenance_message_translations.ar' => 'nullable|string',
            'maintenance_message_translations.en' => 'nullable|string',
            'maintenance_message_translations.fr' => 'nullable|string',
        ]);

        $translations = $validated['maintenance_message_translations'] ?? null;
        $versionData = Arr::except($validated, ['maintenance_message_translations']);

        $version = DB::transaction(function () use ($versionData, $translations) {
            $newVersion = new AppVersion();
            $newVersion->forceFill($versionData);
            $newVersion->save();

            $this->syncMaintenanceMessageTranslations(
                $newVersion,
                $translations
            );

            return $newVersion;
        });

        $version->load('maintenanceMessageTranslations:id,app_version_id,language,message');

        return response()->json([
            'success' => true,
            'message' => 'Version created successfully',
            'data' => $version,
        ], 201);
    }

    /**
     * Update version (from admin dashboard)
     * PUT /api/admin/versions/{id}
     */
    public function update(Request $request, $id)
    {
        $version = AppVersion::findOrFail($id);

        $validated = $request->validate([
            'platform' => 'sometimes|in:ios,android',
            'version' => 'sometimes|string',
            'build_number' => 'sometimes|string',
            'force_update' => 'boolean',
            'release_notes' => 'nullable|string',
            'update_url' => 'sometimes|url',
            'is_active' => 'boolean',

            'maintenance_mode' => 'boolean',
            'maintenance_bypass_version' => 'nullable|string',
            'maintenance_bypass_build_number' => 'nullable|string',
            'maintenance_message_translations' => 'nullable|array',
            'maintenance_message_translations.ar' => 'nullable|string',
            'maintenance_message_translations.en' => 'nullable|string',
            'maintenance_message_translations.fr' => 'nullable|string',
        ]);

        $translations = $validated['maintenance_message_translations'] ?? null;
        $versionData = Arr::except($validated, ['maintenance_message_translations']);

        DB::transaction(function () use ($version, $versionData, $translations) {
            $version->forceFill($versionData);
            $version->save();

            $this->syncMaintenanceMessageTranslations(
                $version,
                $translations
            );
        });

        $version->load('maintenanceMessageTranslations:id,app_version_id,language,message');

        return response()->json([
            'success' => true,
            'message' => 'Version updated successfully',
            'data' => $version,
        ]);
    }

    /**
     * Delete version (from admin dashboard)
     * DELETE /api/admin/versions/{id}
     */
    public function destroy($id)
    {
        $version = AppVersion::findOrFail($id);
        $version->delete();

        return response()->json([
            'success' => true,
            'message' => 'Version deleted successfully',
        ]);
    }

    /**
     * Toggle active status
     * PATCH /api/admin/versions/{id}/toggle-active
     */
    public function toggleActive($id)
    {
        $version = AppVersion::findOrFail($id);
        $version->is_active = !$version->is_active;
        $version->save();

        return response()->json([
            'success' => true,
            'message' => 'Version status updated',
            'data' => $version,
        ]);
    }

    private function resolveLanguage(Request $request): string
    {
        $rawLanguage = strtolower(trim((string) (
            $request->input('accept_lang')
            ?? $request->input('language')
            ?? $request->header('Accept-Language', 'ar')
        )));

        $primaryLanguage = trim(explode(',', $rawLanguage)[0]);
        $language = substr(explode('-', $primaryLanguage)[0], 0, 2);

        if (!in_array($language, ['ar', 'en', 'fr'], true)) {
            return 'ar';
        }

        return $language;
    }

    private function normalizeCheckVersionPayload(Request $request): array
    {
        return [
            'current_version' => (string) ($request->input('current_version')
                ?? $request->input('currentVersion')
                ?? ''),
            'build_number' => (string) ($request->input('build_number')
                ?? $request->input('buildNumber')
                ?? ''),
            'platform' => strtolower(trim((string) ($request->input('platform')
                ?? $request->input('os')
                ?? ''))),
        ];
    }

    private function resolveMaintenanceMessage(AppVersion $version, string $language): string
    {
        $translations = $version->maintenanceMessageTranslations()
            ->whereIn('language', [$language, 'ar'])
            ->get()
            ->keyBy('language');

        $localized = (string) ($translations->get($language)?->message ?? '');

        if ($localized !== '') {
            return $localized;
        }

        $arabic = (string) ($translations->get('ar')?->message ?? '');

        if ($arabic !== '') {
            return $arabic;
        }

        $fallback = (string) ($version->maintenanceMessageTranslations()->first()?->message ?? '');

        if ($fallback !== '') {
            return $fallback;
        }

        return '';
    }

    private function syncMaintenanceMessageTranslations(
        AppVersion $version,
        ?array $translations
    ): void {
        if ($translations === null) {
            return;
        }

        $allowedLanguages = ['ar', 'en', 'fr'];

        foreach ($allowedLanguages as $language) {
            if (!array_key_exists($language, $translations)) {
                continue;
            }

            $message = trim((string) ($translations[$language] ?? ''));

            if ($message === '') {
                $version->maintenanceMessageTranslations()
                    ->where('language', $language)
                    ->delete();
                continue;
            }

            $version->maintenanceMessageTranslations()->updateOrCreate(
                ['language' => $language],
                ['message' => $message]
            );
        }

        // Keep source of truth in translations table only.
    }
}
