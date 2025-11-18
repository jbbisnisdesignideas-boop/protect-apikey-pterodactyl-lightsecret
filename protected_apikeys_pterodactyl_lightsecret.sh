#!/bin/bash
# ============================================================
# Hak Cipta ©𝙡𝙞𝙜𝙝𝙩𝙨𝙚𝙘𝙧𝙚𝙩
# Script Manajemen Protected API Keys + Auto Replace Controller
# ============================================================

PROTECTED_KEYS_FILE="/var/www/pterodactyl/config/protected_keys.json"
TARGET_FILE="/var/www/pterodactyl/app/Http/Controllers/Admin/ApiController.php"

create_file_if_not_exist() {
    if [ ! -f "$PROTECTED_KEYS_FILE" ]; then
        echo "[] " > "$PROTECTED_KEYS_FILE"
        echo "File protected_keys.json berhasil dibuat!"
    fi
}

add_key() {
    read -p "Masukkan API key yang ingin ditambahkan: " key
    create_file_if_not_exist

    jq ". + [\"$key\"] | unique" "$PROTECTED_KEYS_FILE" > tmp.json && mv tmp.json "$PROTECTED_KEYS_FILE"
    echo "API key berhasil ditambahkan!"
}

remove_key() {
    read -p "Masukkan API key yang ingin dihapus: " key
    create_file_if_not_exist

    jq "map(select(. != \"$key\"))" "$PROTECTED_KEYS_FILE" > tmp.json && mv tmp.json "$PROTECTED_KEYS_FILE"
    echo "API key berhasil dihapus!"
}

list_keys() {
    create_file_if_not_exist
    echo "Daftar Protected API Keys:"
    cat "$PROTECTED_KEYS_FILE"
}

overwrite_api_controller() {
    echo "Menimpa file ApiController.php..."

cat > "$TARGET_FILE" << 'EOF'
<?php

namespace Pterodactyl\Http\Controllers\Admin;

use Illuminate\View\View;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Pterodactyl\Models\ApiKey;
use Illuminate\Http\RedirectResponse;
use Prologue\Alerts\AlertsMessageBag;
use Pterodactyl\Services\Acl\Api\AdminAcl;
use Illuminate\View\Factory as ViewFactory;
use Pterodactyl\Http\Controllers\Controller;
use Pterodactyl\Services\Api\KeyCreationService;
use Pterodactyl\Contracts\Repository\ApiKeyRepositoryInterface;
use Pterodactyl\Http\Requests\Admin\Api\StoreApplicationApiKeyRequest;

class ApiController extends Controller
{
    /**
     * ApiController constructor.
     */
    public function __construct(
        private AlertsMessageBag $alert,
        private ApiKeyRepositoryInterface $repository,
        private KeyCreationService $keyCreationService,
        private ViewFactory $view,
    ) {
    }

    /**
     * Load protected API keys from JSON file.
     */
    private function loadProtectedKeys(): array
    {
        $path = base_path('config/protected_keys.json');

        if (!file_exists($path)) {
            return [];
        }

        $json = file_get_contents($path);
        $data = json_decode($json, true);

        return is_array($data) ? $data : [];
    }

    /**
     * Render view showing all of a user's application API keys.
     */
    public function index(Request $request): View
    {
        $keys = $this->repository->getApplicationKeys($request->user());

        // Load daftar API key yang dilindungi dari file JSON
        $protectedKeys = $this->loadProtectedKeys();

        // Jika bukan admin user_id = 1, sembunyikan API key tertentu
        if ($request->user()->id !== 1) {
            $keys = $keys->reject(function ($key) use ($protectedKeys) {
                return in_array($key->identifier, $protectedKeys);
            });
        }

        return $this->view->make('admin.api.index', [
            'keys' => $keys,
        ]);
    }

    /**
     * Render view allowing an admin to create a new application API key.
     *
     * @throws \ReflectionException
     */
    public function create(): View
    {
        $resources = AdminAcl::getResourceList();
        sort($resources);

        return $this->view->make('admin.api.new', [
            'resources' => $resources,
            'permissions' => [
                'r' => AdminAcl::READ,
                'rw' => AdminAcl::READ | AdminAcl::WRITE,
                'n' => AdminAcl::NONE,
            ],
        ]);
    }

    /**
     * Store the new key and redirect the user back to the application key listing.
     *
     * @throws \Pterodactyl\Exceptions\Model\DataValidationException
     */
    public function store(StoreApplicationApiKeyRequest $request): RedirectResponse
    {
        $this->keyCreationService->setKeyType(ApiKey::TYPE_APPLICATION)->handle([
            'memo' => $request->input('memo'),
            'user_id' => $request->user()->id,
        ], $request->getKeyPermissions());

        $this->alert->success('A new application API key has been generated for your account.')->flash();

        return redirect()->route('admin.api.index');
    }

    /**
     * Delete an application API key from the database.
     */
    public function delete(Request $request, string $identifier): Response
    {
        // Load daftar API key yang dilindungi dari file JSON
        $protectedKeys = $this->loadProtectedKeys();

        // Cegah penghapusan jika bukan admin user_id = 1
        if (in_array($identifier, $protectedKeys) && $request->user()->id !== 1) {
            return response('Forbidden', 403);
        }

        $this->repository->deleteApplicationKey($request->user(), $identifier);

        return response('', 204);
    }
}
EOF

    echo "File berhasil ditimpa!"
}

while true; do
    echo ""
    echo "==== MENU ===="
    echo "1. Tambah API Key"
    echo "2. Hapus API Key"
    echo "3. Lihat Protected Keys"
    echo "4. Buat protected_keys.json jika belum ada"
    echo "5. Timpa ApiController.php"
    echo "0. Keluar"
    echo ""

    read -p "Pilih menu: " menu

    case $menu in
        1) add_key ;;
        2) remove_key ;;
        3) list_keys ;;
        4) create_file_if_not_exist ;;
        5) overwrite_api_controller ;;
        0) exit ;;
        *) echo "Pilihan tidak valid!" ;;
    esac
done
