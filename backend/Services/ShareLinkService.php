<?php

namespace App\Services;

class ShareLinkService
{
    public function offerUrl(int $storeId): string
    {
        return $this->baseUrl() . '/open/' . $storeId . '/offers';
    }

    public function packUrl(int $storeId, int $packId): string
    {
        return $this->baseUrl() . '/open/' . $storeId . '/pack/' . $packId;
    }

    public function productUrl(int $storeId, int $productId): string
    {
        return $this->baseUrl() . '/open/' . $storeId . '/product/' . $productId;
    }

    public function promoUrl(string $promoCode): string
    {
        return $this->baseUrl() . '/open/promo/' . rawurlencode($promoCode);
    }

    public function storeHomeUrl(int $storeId): string
    {
        return $this->baseUrl() . '/open/' . $storeId;
    }

    private function baseUrl(): string
    {
        $baseUrl = (string) config('share_links.base_url', config('app.url'));

        return rtrim($baseUrl, '/');
    }
}
