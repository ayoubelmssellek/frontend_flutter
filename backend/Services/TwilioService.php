<?php

namespace App\Services;

use Twilio\Rest\Client as TwilioClient;

class TwilioService
{
    protected $client;
    protected $from;

    public function __construct()
    {
        $this->client = new TwilioClient(
            config('services.twilio.sid'),
            config('services.twilio.token')
        );

        // رقم WhatsApp Sandbox أو رقم WhatsApp Business الرسمي
        $this->from = config('services.twilio.whatsapp_from'); 
    }

    public function sendWhatsApp($to, $message)
    {
        $to = "whatsapp:" . $to; // صيغة الرقم المطلوبة

        return $this->client->messages->create($to, [
            'from' => $this->from,
            'body' => $message,
        ]);
    }
}

