<?php

namespace App\Console\Commands;

use App\Models\Offer;
use App\Models\Pack;
use App\Models\PromoCode;
use App\Services\ShareLinkService;
use Illuminate\Console\Command;

class BackfillShareUrls extends Command
{
    protected $signature   = 'share-urls:backfill';
    protected $description = 'Backfill share_url for existing offers, packs, and promo codes that have null share_url';

    public function handle(ShareLinkService $service): int
    {
        $this->backfillOffers($service);
        $this->backfillPacks($service);
        $this->backfillPromoCodes($service);

        return self::SUCCESS;
    }

    private function backfillOffers(ShareLinkService $service): void
    {
        $offers = Offer::whereNull('share_url')
            ->whereNotNull('business_owner_id')
            ->get();

        $count = 0;
        foreach ($offers as $offer) {
            $offer->share_url = $service->offerUrl((int) $offer->business_owner_id);
            $offer->save();
            $count++;
        }

        $this->info("Offers backfilled: {$count}");
    }

    private function backfillPacks(ShareLinkService $service): void
    {
        $packs = Pack::whereNull('share_url')->get();

        $count = 0;
        foreach ($packs as $pack) {
            $pack->share_url = $service->packUrl((int) $pack->business_owner_id, (int) $pack->id);
            $pack->save();
            $count++;
        }

        $this->info("Packs backfilled: {$count}");
    }

    private function backfillPromoCodes(ShareLinkService $service): void
    {
        $codes = PromoCode::whereNull('share_url')->get();

        $count = 0;
        foreach ($codes as $code) {
            $code->share_url = $service->promoUrl($code->code);
            $code->save();
            $count++;
        }

        $this->info("Promo codes backfilled: {$count}");
    }
}
